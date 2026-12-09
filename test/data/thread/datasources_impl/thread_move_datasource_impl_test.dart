import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_pending_sends_extension.dart';
import 'package:twake_chat/data/thread/datasources_impl/thread_move_datasource_impl.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/domain/thread/exceptions/thread_exception.dart';

import 'thread_move_datasource_impl_test.mocks.dart';

@GenerateNiceMocks([
  MockSpec<Client>(),
  MockSpec<Room>(),
  MockSpec<DatabaseApi>(),
])
void main() {
  const roomId = '!room:example.com';
  const quotedId = r'$quoted';
  const rootId = r'$root';
  const generatedTxid = 'txid-copy';
  const txid =
      '${ClientPendingSendsExtension.notResentTxidPrefix}$generatedTxid';
  const reply = MovableMessage(
    roomId: roomId,
    eventId: r'$reply',
    quotedEventId: quotedId,
    traits: {},
  );

  late MockClient client;
  late MockRoom room;
  late MockDatabaseApi database;
  late ThreadMoveDatasourceImpl datasource;

  Event eventOf(
    String eventId, {
    Map<String, Object?> content = const {'msgtype': 'm.text', 'body': 'hi'},
    Map<String, Object?>? unsigned,
  }) => Event(
    content: content,
    type: EventTypes.Message,
    eventId: eventId,
    senderId: '@alice:example.com',
    originServerTs: DateTime(2026),
    unsigned: unsigned,
    room: room,
  );

  void givenEvent(Event event) =>
      when(room.getEventById(event.eventId)).thenAnswer((_) async => event);

  void givenSendReturns(String? eventId) => when(
    room.sendEvent(
      any,
      txid: anyNamed('txid'),
      threadRootEventId: anyNamed('threadRootEventId'),
      threadLastEventId: anyNamed('threadLastEventId'),
    ),
  ).thenAnswer((_) async => eventId);

  setUp(() {
    client = MockClient();
    room = MockRoom();
    database = MockDatabaseApi();
    when(room.id).thenReturn(roomId);
    when(room.client).thenReturn(client);
    when(client.database).thenReturn(database);
    when(client.generateUniqueTransactionId()).thenReturn(generatedTxid);
    when(client.onCancelSendEvent).thenReturn(CachedStreamController());
    when(client.onSyncStatus).thenReturn(CachedStreamController());
    when(client.getRoomById(roomId)).thenReturn(room);
    datasource = ThreadMoveDatasourceImpl(client);
  });

  group('findThreadRootFor', () {
    Future<String?> find() => datasource.findThreadRootFor(reply);

    test(
      'findThreadRootFor_whenTheQuotedMessageIsInTheRoom_returnsIt',
      () async {
        givenEvent(eventOf(quotedId));

        expect(await find(), quotedId);
      },
    );

    test(
      'findThreadRootFor_whenTheQuotedMessageIsInAThread_returnsItsRoot',
      () async {
        givenEvent(
          eventOf(
            quotedId,
            content: {
              'msgtype': 'm.text',
              'body': 'in a thread',
              'm.relates_to': {'rel_type': 'm.thread', 'event_id': rootId},
            },
          ),
        );

        expect(await find(), rootId);
      },
    );

    test(
      'findThreadRootFor_whenTheQuotedMessageHasAnotherRelation_returnsNull',
      () async {
        givenEvent(
          eventOf(
            quotedId,
            content: {
              'msgtype': 'm.text',
              'body': '* edit',
              'm.relates_to': {'rel_type': 'm.replace', 'event_id': rootId},
            },
          ),
        );

        expect(await find(), isNull);
      },
    );

    test(
      'findThreadRootFor_whenTheQuotedMessageIsDeleted_returnsNull',
      () async {
        givenEvent(
          eventOf(
            quotedId,
            unsigned: {
              'redacted_because': {
                'type': EventTypes.Redaction,
                'event_id': r'$redaction',
                'sender': '@alice:example.com',
                'origin_server_ts': 0,
                'content': <String, Object?>{},
              },
            },
          ),
        );

        expect(await find(), isNull);
      },
    );

    test(
      'findThreadRootFor_whenTheQuotedMessageCannotBeLoaded_returnsNull',
      () async {
        when(room.getEventById(quotedId)).thenThrow(Exception('offline'));

        expect(await find(), isNull);
      },
    );

    test('findThreadRootFor_whenTheMessageQuotesNothing_returnsNull', () async {
      expect(
        await datasource.findThreadRootFor(reply.copyWith(quotedEventId: null)),
        isNull,
      );
      verifyNever(room.getEventById(any));
    });

    test('findThreadRootFor_whenTheRoomIsUnknown_returnsNull', () async {
      when(client.getRoomById(roomId)).thenReturn(null);

      expect(await find(), isNull);
    });
  });

  group('sendCopyToThread', () {
    Future<void> send(Map<String, Object?> content) => datasource
        .sendCopyToThread(reply, threadRootId: rootId, content: content);

    test(
      'sendCopyToThread_whenTheServerCannotBeReached_failsWithoutSending',
      () async {
        when(client.onSyncStatus).thenReturn(
          CachedStreamController(
            SyncStatusUpdate(
              SyncStatus.error,
              error: SdkError(
                exception: SyncConnectionException(
                  const SocketException('Network is unreachable'),
                ),
              ),
            ),
          ),
        );
        givenEvent(eventOf(rootId));
        givenSendReturns(r'$copy');

        await expectLater(
          send({'msgtype': 'm.text', 'body': 'hi'}),
          throwsA(isA<ThreadMessageNotSentException>()),
        );
        verifyNever(
          room.sendEvent(
            any,
            txid: anyNamed('txid'),
            threadRootEventId: anyNamed('threadRootEventId'),
            threadLastEventId: anyNamed('threadLastEventId'),
          ),
        );
      },
    );

    test(
      'sendCopyToThread_whenTheLastSyncFailedOnTheServer_stillSends',
      () async {
        when(client.onSyncStatus).thenReturn(
          CachedStreamController(
            SyncStatusUpdate(
              SyncStatus.error,
              error: SdkError(
                exception: MatrixException.fromJson({
                  'errcode': 'M_UNKNOWN',
                  'error': 'boom',
                }),
              ),
            ),
          ),
        );
        givenEvent(eventOf(rootId));
        givenSendReturns(r'$copy');

        await send({'msgtype': 'm.text', 'body': 'hi'});

        verify(
          room.sendEvent(
            any,
            txid: txid,
            threadRootEventId: rootId,
            threadLastEventId: rootId,
          ),
        );
      },
    );

    test('sendCopyToThread_sendsTheMessageAsItReadsIntoTheThread', () async {
      givenEvent(eventOf(rootId));
      givenSendReturns(r'$copy');

      await send({
        'msgtype': 'm.image',
        'body': '> <@bob:example.com> quoted\n\nphoto.png',
        'format': 'org.matrix.custom.html',
        'formatted_body':
            '<mx-reply><blockquote>quoted</blockquote></mx-reply>photo',
        'url': 'mxc://example.com/photo',
        'm.relates_to': {
          'm.in_reply_to': {'event_id': quotedId},
        },
        'm.new_content': {'body': 'photo.png'},
        'm.mentions': {
          'user_ids': ['@bob:example.com'],
        },
      });

      final sent = verify(
        room.sendEvent(
          captureAny,
          txid: txid,
          threadRootEventId: rootId,
          threadLastEventId: rootId,
        ),
      ).captured.single;
      expect(sent, {
        'msgtype': 'm.image',
        'body': 'photo.png',
        'format': 'org.matrix.custom.html',
        'formatted_body': 'photo',
        'url': 'mxc://example.com/photo',
        'm.mentions': <String, Object?>{},
      });
    });

    test('sendCopyToThread_whenTheSdkDoesNotSend_throws', () async {
      givenEvent(eventOf(rootId));
      givenSendReturns(null);

      await expectLater(
        send({'msgtype': 'm.text', 'body': 'hello'}),
        throwsA(isA<ThreadMessageNotSentException>()),
      );
    });

    test(
      'sendCopyToThread_whenTheSdkDoesNotSend_removesTheFailedCopy',
      () async {
        givenEvent(eventOf(rootId));
        givenSendReturns(null);
        when(database.getEventById(txid, room)).thenAnswer(
          (_) async => Event(
            content: const {'msgtype': 'm.text', 'body': 'hello'},
            type: EventTypes.Message,
            eventId: txid,
            senderId: '@alice:example.com',
            originServerTs: DateTime(2026),
            status: EventStatus.error,
            room: room,
          ),
        );

        await expectLater(
          send({'msgtype': 'm.text', 'body': 'hello'}),
          throwsA(isA<ThreadMessageNotSentException>()),
        );
        verify(database.removeEvent(txid, roomId)).called(1);
      },
    );

    test('sendCopyToThread_whenTheServerRefuses_throws', () async {
      givenEvent(eventOf(rootId));
      when(
        room.sendEvent(
          any,
          txid: anyNamed('txid'),
          threadRootEventId: anyNamed('threadRootEventId'),
          threadLastEventId: anyNamed('threadLastEventId'),
        ),
      ).thenThrow(Exception('forbidden'));

      await expectLater(
        send({'msgtype': 'm.text', 'body': 'hello'}),
        throwsA(isA<ThreadMessageNotSentException>()),
      );
    });

    Future<Object?> sentBodyOf(String body) async {
      givenEvent(eventOf(rootId));
      givenSendReturns(r'$copy');

      await send({'msgtype': 'm.text', 'body': body});

      final sent =
          verify(
                room.sendEvent(
                  captureAny,
                  txid: anyNamed('txid'),
                  threadRootEventId: anyNamed('threadRootEventId'),
                  threadLastEventId: anyNamed('threadLastEventId'),
                ),
              ).captured.single
              as Map<String, Object?>;
      return sent['body'];
    }

    test('sendCopyToThread_keepsTheUsersOwnLeadingQuote', () async {
      expect(
        await sentBodyOf(
          '> <@bob:example.com> hello\n\n> As you said\nI disagree',
        ),
        '> As you said\nI disagree',
      );
    });

    test('sendCopyToThread_removesAnEmoteReplyFallback', () async {
      expect(
        await sentBodyOf('> * <@bob:example.com> waves\n\nhello'),
        'hello',
      );
    });

    test(
      'sendCopyToThread_withoutAFallbackSeparator_keepsTheWholeBody',
      () async {
        expect(
          await sentBodyOf('> <@bob:example.com> literal text'),
          '> <@bob:example.com> literal text',
        );
      },
    );

    test(
      'sendCopyToThread_whenNoBlankLineEndsTheQuote_keepsTheWholeBody',
      () async {
        expect(
          await sentBodyOf('> <@bob:example.com> quoted\nhello'),
          '> <@bob:example.com> quoted\nhello',
        );
      },
    );

    test('sendCopyToThread_whenTheRoomIsUnknown_throws', () async {
      when(client.getRoomById(roomId)).thenReturn(null);

      await expectLater(
        send({'msgtype': 'm.text', 'body': 'hello'}),
        throwsA(isA<ThreadRoomNotFoundException>()),
      );
    });
  });

  test('redact_whenTheServerRefuses_throws', () async {
    when(
      room.redactEvent(r'$reply', reason: anyNamed('reason')),
    ).thenThrow(Exception('forbidden'));

    await expectLater(datasource.redact(reply), throwsA(isA<Exception>()));
  });

  test('redact_redactsTheEventInItsRoomWithTheReason', () async {
    when(
      room.redactEvent(r'$reply', reason: anyNamed('reason')),
    ).thenAnswer((_) async => r'$redaction');

    await datasource.redact(reply);

    verify(
      room.redactEvent(
        r'$reply',
        reason: ThreadMoveDatasourceImpl.redactionReason,
      ),
    ).called(1);
  });
}
