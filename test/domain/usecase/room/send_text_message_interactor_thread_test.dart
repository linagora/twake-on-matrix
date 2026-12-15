import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/domain/usecase/room/send_text_message_interactor.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_send_target.dart';

import 'send_text_message_interactor_test.mocks.dart';

/// THR-M-05: every text sent from the thread screen (text, mention, emoji,
/// command) carries the thread relation: the `ThreadSendTarget` root and
/// last event of the thread. A message quoted on the thread screen goes
/// with it as `inReplyTo` (Clément, 2026-11-26, reverses "never inReplyTo");
/// what the server then receives is in
/// `send_text_reply_to_thread_event_test.dart`.
void main() {
  const rootId = r'$root';
  const lastId = r'$last';

  late SendTextMessageInteractor interactor;
  late MockRoom room;
  late MockClient client;

  PostExpectation<Future<String?>> whenSend() => when(
    room.sendEvent(
      any,
      txid: anyNamed('txid'),
      inReplyTo: anyNamed('inReplyTo'),
      editEventId: anyNamed('editEventId'),
      threadRootEventId: anyNamed('threadRootEventId'),
      threadLastEventId: anyNamed('threadLastEventId'),
    ),
  );

  void verifyNoOtherSend() {
    verifyNever(
      room.sendTextEvent(
        any,
        inReplyTo: anyNamed('inReplyTo'),
        editEventId: anyNamed('editEventId'),
        parseCommands: anyNamed('parseCommands'),
        threadRootEventId: anyNamed('threadRootEventId'),
        threadLastEventId: anyNamed('threadLastEventId'),
      ),
    );
    verifyNever(
      room.sendEvent(
        any,
        txid: anyNamed('txid'),
        inReplyTo: anyNamed('inReplyTo'),
        editEventId: anyNamed('editEventId'),
        threadRootEventId: anyNamed('threadRootEventId'),
        threadLastEventId: anyNamed('threadLastEventId'),
      ),
    );
  }

  setUp(() {
    interactor = SendTextMessageInteractor(
      splitter: const MessageSplitter(maxLength: 5),
      sendQueue: RoomSendQueueService(),
    );
    room = MockRoom();
    when(room.id).thenReturn('!room:example.org');
    client = MockClient();
    when(room.client).thenReturn(client);
    when(client.commands).thenReturn({'me': (_, _) => null});
    when(client.onTimelineEvent).thenReturn(CachedStreamController<Event>());
    when(
      room.sendTextEvent(
        any,
        inReplyTo: anyNamed('inReplyTo'),
        editEventId: anyNamed('editEventId'),
        parseCommands: anyNamed('parseCommands'),
        threadRootEventId: anyNamed('threadRootEventId'),
        threadLastEventId: anyNamed('threadLastEventId'),
      ),
    ).thenAnswer((_) async => r'$sent');
    whenSend().thenAnswer((_) async => r'$sent');
  });

  test('a text sent in a thread carries the root and the last event', () async {
    await interactor.execute(
      room: room,
      text: 'hello',
      thread: const ThreadSendTarget(rootEventId: rootId, lastEventId: lastId),
    );

    // Omitted named arguments must be null: no inReplyTo.
    verify(
      room.sendEvent(
        argThat(containsPair('body', 'hello')),
        threadRootEventId: rootId,
        threadLastEventId: lastId,
      ),
    ).called(1);
    verifyNoOtherSend();
  });

  test('a mention or an emoji is sent in the thread like any text', () async {
    const text = '@bob 🎉';
    interactor = SendTextMessageInteractor(
      splitter: const MessageSplitter(maxLength: 100),
      sendQueue: RoomSendQueueService(),
    );

    await interactor.execute(
      room: room,
      text: text,
      thread: const ThreadSendTarget(rootEventId: rootId, lastEventId: lastId),
    );

    verify(
      room.sendEvent(
        argThat(containsPair('body', text)),
        threadRootEventId: rootId,
        threadLastEventId: lastId,
      ),
    ).called(1);
  });

  test(
    'a message quoted in a thread is sent as inReplyTo, in the thread',
    () async {
      final MockEvent quoted = MockEvent();

      await interactor.execute(
        room: room,
        text: 'hello',
        inReplyTo: quoted,
        thread: const ThreadSendTarget(
          rootEventId: rootId,
          lastEventId: lastId,
        ),
      );

      verify(
        room.sendEvent(
          argThat(containsPair('body', 'hello')),
          inReplyTo: quoted,
          editEventId: anyNamed('editEventId'),
          threadRootEventId: rootId,
          threadLastEventId: anyNamed('threadLastEventId'),
        ),
      ).called(1);
      verifyNoOtherSend();
    },
  );

  test(
    'a known command sent in a thread carries the thread relation',
    () async {
      const command = '/me waves';

      await interactor.execute(
        room: room,
        text: command,
        thread: const ThreadSendTarget(
          rootEventId: rootId,
          lastEventId: lastId,
        ),
      );

      verify(
        room.sendTextEvent(
          command,
          parseCommands: true,
          threadRootEventId: rootId,
          threadLastEventId: lastId,
        ),
      ).called(1);
      verifyNoOtherSend();
    },
  );

  test('every part of a long text stays in the thread, following the last '
      'event known when the send started, even while the server cannot be '
      'reached', () async {
    // Arrange: the SDK shows each part at once; the server never answers.
    final CachedStreamController<Event> timelineEvents =
        CachedStreamController<Event>();
    when(client.onTimelineEvent).thenReturn(timelineEvents);
    when(client.userID).thenReturn('@me:example.org');
    whenSend().thenAnswer((invocation) {
      timelineEvents.add(
        Event(
          content: {
            'body': (invocation.positionalArguments.first as Map)['body'],
          },
          type: EventTypes.Message,
          eventId: 'txid',
          senderId: '@me:example.org',
          originServerTs: DateTime(2026),
          room: room,
          status: EventStatus.sending,
        ),
      );
      return Completer<String?>().future;
    });

    // Act: twelve characters, three parts of five.
    unawaited(
      interactor.execute(
        room: room,
        text: 'abcdefghijkl',
        thread: const ThreadSendTarget(
          rootEventId: rootId,
          lastEventId: lastId,
        ),
      ),
    );
    await pumpEventQueue();

    // Assert
    verifyInOrder([
      for (final String part in ['abcde', 'fghij', 'kl'])
        room.sendEvent(
          argThat(containsPair('body', part)),
          threadRootEventId: rootId,
          threadLastEventId: lastId,
        ),
    ]);
    verifyNoOtherSend();
  });

  /// An edit (`m.replace`) is not a thread reply: the SDK copies the content,
  /// thread relation included, into `m.new_content` (room.dart:1308-1325).
  /// Editing the root from its thread would make it a reply of itself.
  group('editing from the thread screen', () {
    Event textEvent(String eventId) => Event(
      content: {'msgtype': MessageTypes.Text, 'body': 'before'},
      type: EventTypes.Message,
      eventId: eventId,
      senderId: '@alice:example.org',
      originServerTs: DateTime(2026),
      room: room,
    );

    test('editing the root sends no thread relation', () async {
      // Longer than maxLength: an edit is not split either.
      await interactor.execute(
        room: room,
        text: 'fixed root',
        editEvent: textEvent(rootId),
        thread: const ThreadSendTarget(
          rootEventId: rootId,
          lastEventId: lastId,
        ),
      );

      // Omitted named arguments must be null: no thread ids.
      verify(
        room.sendEvent(
          argThat(containsPair('body', 'fixed root')),
          editEventId: rootId,
        ),
      ).called(1);
      verifyNoOtherSend();
    });

    test('editing a reply sends no thread relation', () async {
      await interactor.execute(
        room: room,
        text: 'fixed reply',
        editEvent: textEvent(r'$reply'),
        thread: const ThreadSendTarget(
          rootEventId: rootId,
          lastEventId: lastId,
        ),
      );

      verify(
        room.sendEvent(
          argThat(containsPair('body', 'fixed reply')),
          editEventId: r'$reply',
        ),
      ).called(1);
      verifyNoOtherSend();
    });
  });

  test('a text sent outside a thread carries no thread relation', () async {
    await interactor.execute(room: room, text: 'hello');

    verify(room.sendEvent(argThat(containsPair('body', 'hello')))).called(1);
    verifyNoOtherSend();
  });
}
