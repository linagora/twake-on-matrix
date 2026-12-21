import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/domain/usecase/room/send_text_message_interactor.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_pending_sends_extension.dart';

import 'client_pending_sends_extension_test.mocks.dart';

@GenerateNiceMocks([
  MockSpec<Client>(),
  MockSpec<Room>(),
  MockSpec<DatabaseApi>(),
])
class _Client extends MockClient implements TransactionIdsOfThisRun {
  final Set<String> ofThisRun = {};
  bool forgotten = false;

  @override
  bool isOfThisRun(String txid) => !forgotten && ofThisRun.contains(txid);

  @override
  void forgetTransactionIdsOfThisRun() => forgotten = true;
}

void main() {
  const String me = '@alice:example.org';
  late RoomSendQueueService sendQueue;
  late _Client client;
  late MockRoom room;
  late MockDatabaseApi database;
  late CachedStreamController<Event> timelineEvents;
  late List<String> sentTxids;

  Event stored(
    String txid, {
    EventStatus status = EventStatus.sending,
    String msgtype = MessageTypes.Text,
    String type = EventTypes.Message,
    DateTime? sentAt,
    Map<String, Object?>? relatesTo,
    Map<String, Object?> media = const {},
  }) => Event(
    content: {
      'msgtype': msgtype,
      'body': txid,
      'm.relates_to': ?relatesTo,
      ...media,
    },
    type: type,
    eventId: txid,
    senderId: me,
    originServerTs: sentAt ?? DateTime(2026),
    room: room,
    status: status,
    unsigned: {'transaction_id': txid},
  );

  setUp(() {
    sendQueue = RoomSendQueueService();
    client = _Client();
    room = MockRoom();
    database = MockDatabaseApi();
    timelineEvents = CachedStreamController<Event>();
    sentTxids = [];
    when(client.roomsLoading).thenAnswer((_) async {});
    when(client.rooms).thenReturn([room]);
    when(client.database).thenReturn(database);
    when(client.userID).thenReturn(me);
    when(client.onTimelineEvent).thenReturn(timelineEvents);
    when(client.commands).thenReturn({});
    when(client.onCancelSendEvent).thenReturn(CachedStreamController<String>());
    when(room.id).thenReturn('!room:example.org');
    when(room.client).thenReturn(client);
    when(room.sendingQueueEventsByTxId).thenReturn([]);
    when(database.transaction(any)).thenAnswer(
      (invocation) =>
          (invocation.positionalArguments.first as Future<void> Function())(),
    );
    // The SDK shows the text at once; the server never answers.
    when(
      room.sendEvent(any, type: anyNamed('type'), txid: anyNamed('txid')),
    ).thenAnswer((invocation) {
      final String txid = invocation.namedArguments[#txid] as String;
      sentTxids.add(txid);
      timelineEvents.add(stored(txid));
      return Completer<String?>().future;
    });
  });

  test('should send the pending texts again, oldest first, with their '
      'transaction id', () async {
    // Arrange: the store lists the newest first.
    when(
      database.getEventList(room, onlySending: true),
    ).thenAnswer((_) async => [stored('second'), stored('first')]);

    // Act
    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    // Assert
    expect(sentTxids, equals(['first', 'second']));
    verify(
      room.sendEvent(
        {'msgtype': MessageTypes.Text, 'body': 'first'},
        type: EventTypes.Message,
        txid: 'first',
      ),
    ).called(1);
  });

  test('should send a pending poll vote and end again, with their type and '
      'transaction id', () async {
    when(database.getEventList(room, onlySending: true)).thenAnswer(
      (_) async => [
        stored('end', type: PollEventTypes.end),
        stored('vote', type: PollEventTypes.response),
      ],
    );

    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    expect(sentTxids, equals(['vote', 'end']));
    verify(
      room.sendEvent(any, type: PollEventTypes.response, txid: 'vote'),
    ).called(1);
    verify(
      room.sendEvent(any, type: PollEventTypes.end, txid: 'end'),
    ).called(1);
    verifyNever(client.handleSync(any));
  });

  test('should fail, not resend, the pending texts and poll sends of a '
      'direct room the peer left, once the peer is loaded', () async {
    var peerLoaded = false;
    when(room.directChatMatrixID).thenReturn('@peer:example.org');
    when(
      room.requestUser(
        '@peer:example.org',
        ignoreErrors: true,
        requestState: false,
        requestProfile: false,
      ),
    ).thenAnswer((_) async {
      peerLoaded = true;
      return null;
    });
    when(room.isAbandonedDMRoom).thenAnswer((_) => peerLoaded);
    when(database.getEventById(any, room)).thenAnswer(
      (invocation) async => stored(invocation.positionalArguments.first),
    );
    when(database.getEventList(room, onlySending: true)).thenAnswer(
      (_) async => [
        stored('vote', type: PollEventTypes.response),
        stored('text'),
      ],
    );

    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    final SyncUpdate update =
        verify(client.handleSync(captureAny)).captured.single as SyncUpdate;
    expect(
      update.rooms!.join!['!room:example.org']!.timeline!.events!.map(
        (event) => event.eventId,
      ),
      equals(['text', 'vote']),
    );
    expect(sentTxids, isEmpty);
  });

  test('should fail the pending sends of a direct room the peer left when '
      'the account data loads after the rooms', () async {
    final accountData = Completer<void>();
    var peerLoaded = false;
    when(client.accountDataLoading).thenAnswer((_) => accountData.future);
    when(
      room.directChatMatrixID,
    ).thenAnswer((_) => accountData.isCompleted ? '@peer:example.org' : null);
    when(
      room.requestUser(
        '@peer:example.org',
        ignoreErrors: true,
        requestState: false,
        requestProfile: false,
      ),
    ).thenAnswer((_) async {
      peerLoaded = true;
      return null;
    });
    when(room.isAbandonedDMRoom).thenAnswer((_) => peerLoaded);
    when(
      database.getEventById(any, room),
    ).thenAnswer((_) async => stored('text'));
    when(
      database.getEventList(room, onlySending: true),
    ).thenAnswer((_) async => [stored('text')]);

    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();
    accountData.complete();
    await pumpEventQueue();

    expect(sentTxids, isEmpty);
    verify(client.handleSync(any)).called(1);
  });

  test('should keep the pending sends ahead of a new send while the '
      'account data loads', () async {
    final accountData = Completer<void>();
    when(client.accountDataLoading).thenAnswer((_) => accountData.future);
    when(
      database.getEventList(room, onlySending: true),
    ).thenAnswer((_) async => [stored('pending')]);

    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();
    unawaited(sendQueue.enqueue(room.id, () async => sentTxids.add('typed')));
    await pumpEventQueue();
    accountData.complete();
    await pumpEventQueue();

    expect(sentTxids, equals(['pending', 'typed']));
  });

  test('should send a pending text again when the clock went back since '
      'it was typed', () async {
    // Arrange
    when(database.getEventList(room, onlySending: true)).thenAnswer(
      (_) async => [
        stored('ahead', sentAt: DateTime.now().add(const Duration(days: 1))),
      ],
    );

    // Act
    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    // Assert
    expect(sentTxids, equals(['ahead']));
  });

  test('should leave a file the server confirmed while the pending sends '
      'were sorted', () async {
    // Arrange: the sync replaced the echo before it could be failed.
    when(
      database.getEventList(room, onlySending: true),
    ).thenAnswer((_) async => [stored('image', msgtype: MessageTypes.Image)]);
    when(database.getEventById('image', room)).thenAnswer((_) async => null);

    // Act
    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    // Assert
    verifyNever(client.handleSync(any));
  });

  test('should send a pending caption edit again: it has no file to '
      'upload', () async {
    // Arrange
    when(database.getEventList(room, onlySending: true)).thenAnswer(
      (_) async => [
        stored(
          'captionEdit',
          msgtype: MessageTypes.Image,
          relatesTo: {
            'rel_type': RelationshipTypes.edit,
            'event_id': r'$image',
          },
        ),
      ],
    );

    // Act
    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    // Assert
    expect(sentTxids, equals(['captionEdit']));
    verifyNever(client.handleSync(any));
  });

  test('should send a pending file again when its upload was done before '
      'the restart, as a forward', () async {
    // Arrange
    when(database.getEventList(room, onlySending: true)).thenAnswer(
      (_) async => [
        stored(
          'forwarded',
          msgtype: MessageTypes.Image,
          media: {'url': 'mxc://example.org/image'},
        ),
        stored(
          'encrypted',
          msgtype: MessageTypes.File,
          media: {
            'file': {'url': 'mxc://example.org/file'},
          },
        ),
      ],
    );

    // Act
    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    // Assert
    expect(sentTxids, equals(['encrypted', 'forwarded']));
    verifyNever(client.handleSync(any));
  });

  test('should forget the transaction ids of this run once the pending '
      'sends are sorted, while the resent texts still wait', () async {
    // Arrange
    when(
      database.getEventList(room, onlySending: true),
    ).thenAnswer((_) async => [stored('pending')]);

    // Act
    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    // Assert
    expect(sentTxids, equals(['pending']));
    expect(client.forgotten, isTrue);
  });

  test('should drop, not resend, a pending send of a previous run that '
      'must not be resent', () async {
    // Arrange
    const String moveCopy =
        '${ClientPendingSendsExtension.notResentTxidPrefix}copy';
    when(
      database.getEventList(room, onlySending: true),
    ).thenAnswer((_) async => [stored(moveCopy)]);

    // Act
    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    // Assert
    expect(sentTxids, isEmpty);
    verify(database.removeEvent(moveCopy, '!room:example.org')).called(1);
  });

  test(
    'should leave refused texts, files and texts already being sent',
    () async {
      // Arrange
      when(room.sendingQueueEventsByTxId).thenReturn(['inQueue']);
      when(database.getEventList(room, onlySending: true)).thenAnswer(
        (_) async => [
          stored('refused', status: EventStatus.error),
          stored('image', msgtype: MessageTypes.Image),
          stored('inQueue'),
          stored('pending'),
        ],
      );

      // Act
      unawaited(client.resumePendingSends(sendQueue));
      await pumpEventQueue();

      // Assert
      expect(sentTxids, equals(['pending']));
    },
  );

  test(
    'should send a text typed after the restart after the pending ones',
    () async {
      // Arrange
      final Completer<List<Event>> store = Completer<List<Event>>();
      when(
        database.getEventList(room, onlySending: true),
      ).thenAnswer((_) => store.future);
      when(
        room.sendEvent(any, type: anyNamed('type'), txid: anyNamed('txid')),
      ).thenAnswer((invocation) {
        final String txid =
            invocation.namedArguments[#txid] as String? ??
            (invocation.positionalArguments.first as Map)['body'] as String;
        sentTxids.add(txid);
        timelineEvents.add(stored(txid));
        return Completer<String?>().future;
      });
      final SendTextMessageInteractor sendText = SendTextMessageInteractor(
        splitter: const MessageSplitter(maxLength: 100),
        sendQueue: sendQueue,
      );

      // Act
      unawaited(client.resumePendingSends(sendQueue));
      await pumpEventQueue();
      unawaited(sendText.execute(room: room, text: 'typed'));
      await pumpEventQueue();
      store.complete([stored('pending')]);
      await pumpEventQueue();

      // Assert
      expect(sentTxids, equals(['pending', 'typed']));
    },
  );

  test('should still wait for the resends of the other rooms when the '
      'pending sends of one room cannot be sorted', () async {
    // Arrange
    final MockRoom broken = MockRoom();
    when(broken.id).thenReturn('!broken:example.org');
    when(broken.client).thenReturn(client);
    when(client.rooms).thenReturn([broken, room]);
    when(
      database.getEventList(broken, onlySending: true),
    ).thenThrow(Exception('store unavailable'));
    when(
      database.getEventList(room, onlySending: true),
    ).thenAnswer((_) async => [stored('pending')]);
    final Completer<String?> serverAnswer = Completer();
    when(
      room.sendEvent(any, type: anyNamed('type'), txid: anyNamed('txid')),
    ).thenAnswer((invocation) {
      timelineEvents.add(stored(invocation.namedArguments[#txid] as String));
      return serverAnswer.future;
    });
    bool resumed = false;

    // Act
    final Future<void> resume = client
        .resumePendingSends(sendQueue)
        .then((_) => resumed = true);
    await pumpEventQueue();
    final bool resumedBeforeAnswer = resumed;
    serverAnswer.complete(r'$sent');
    await resume;

    // Assert
    expect(resumedBeforeAnswer, isFalse);
    expect(resumed, isTrue);
  });

  test('should fail the files and reactions a previous run left sending, '
      'and only those', () async {
    // Arrange
    when(room.sendingQueueEventsByTxId).thenReturn(['inQueue']);
    client.ofThisRun.add('uploading');
    when(database.getEventById(any, room)).thenAnswer(
      (invocation) async => stored(invocation.positionalArguments.first),
    );
    when(database.getEventList(room, onlySending: true)).thenAnswer(
      (_) async => [
        // The clock went back since this file was sent.
        stored(
          'clockBack',
          msgtype: MessageTypes.Image,
          sentAt: DateTime.now().add(const Duration(days: 1)),
        ),
        stored('image', msgtype: MessageTypes.Image),
        stored('reaction', type: EventTypes.Reaction),
        stored('uploading', msgtype: MessageTypes.File),
        stored('inQueue', msgtype: MessageTypes.Video),
        stored(
          'refused',
          status: EventStatus.error,
          msgtype: MessageTypes.Audio,
        ),
      ],
    );

    // Act
    unawaited(client.resumePendingSends(sendQueue));
    await pumpEventQueue();

    // Assert
    final SyncUpdate update =
        verify(client.handleSync(captureAny)).captured.single as SyncUpdate;
    final List<MatrixEvent> failed =
        update.rooms!.join!['!room:example.org']!.timeline!.events!;
    expect(
      failed.map((event) => event.eventId),
      equals(['reaction', 'image', 'clockBack']),
    );
    expect(
      failed.map((event) => event.unsigned![messageSendingStatusKey]),
      everyElement(EventStatus.error.intValue),
    );
    expect(sentTxids, isEmpty);
  });
}
