import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:http/http.dart' as http;
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source_impl.dart';
import 'package:twake_chat/data/assistant_consent/models/assistant_consent_content.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/exceptions/assistant_consent_exception.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';

import '../../../fake_client.dart' show MockDatabase;
import 'assistant_consent_source_impl_test.mocks.dart';

class _OtherFailure implements Exception {
  const _OtherFailure();
}

class _Observed<T> extends CachedStreamController<T> {
  final _events = StreamController<T>.broadcast();

  bool get isListened => _events.hasListener;

  @override
  Stream<T> get stream => _events.stream;
}

@GenerateNiceMocks([
  MockSpec<Client>(),
  MockSpec<Room>(),
  MockSpec<DatabaseApi>(),
])
void main() {
  const roomId = '!dm:example.com';
  const asker = '@asker:example.com';
  const me = '@me:example.com';
  const assistant = '@hermes_asker:example.com';
  const otherAssistant = '@hermes_other:example.com';
  const consentType = AssistantConsentContent.consentType;
  final now = DateTime.fromMillisecondsSinceEpoch(9000);

  late MockClient client;
  late MockRoom room;
  late MockDatabaseApi database;
  late Map<String, Map<String, StrippedStateEvent>> states;
  late RoomSendQueueService saves;

  Event state(
    String type,
    String senderId,
    Map<String, Object?> content, {
    required int ts,
  }) => Event(
    content: content,
    type: type,
    eventId: '\$$type$senderId$ts',
    senderId: senderId,
    originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
    stateKey: senderId,
    room: room,
  );

  void put(Event event) => (states[event.type] ??= {})[event.stateKey!] = event;

  void putAnswer(String sender, Map<String, Object?> content, int ts) =>
      put(state(consentType, sender, content, ts: ts));

  Event request({bool requested = true, int ts = 2000}) => state(
    AssistantConsentContent.requestType,
    asker,
    {'assistant_id': assistant, 'requested': requested, 'ts': ts},
    ts: ts,
  );

  AssistantConsentSourceImpl source({List<Client>? clients}) =>
      AssistantConsentSourceImpl(
        clients ?? [client],
        saves: saves,
        reader: const RoomAssistantConsentReader(),
        now: () => now,
      );

  Future<void> save({
    String userId = me,
    String roomId = roomId,
    String assistantId = assistant,
    List<Client>? clients,
  }) => source(clients: clients).saveAnswer(
    userId: userId,
    roomId: roomId,
    assistantId: assistantId,
    accepted: true,
  );

  MatrixException serverError(String errcode) =>
      MatrixException.fromJson({'errcode': errcode, 'error': 'error'});

  void savedOnServer(
    MockClient on,
    String userId, {
    required Map<String, Object?> content,
    String? sender,
    int ts = 1500,
  }) =>
      when(
        on.getRoomStateWithKey(
          roomId,
          consentType,
          userId,
          format: Format.event,
        ),
      ).thenAnswer(
        (_) async => {
          'type': consentType,
          'sender': sender ?? userId,
          'state_key': userId,
          'origin_server_ts': ts,
          'content': content,
        },
      );

  void nothingSavedOnServer(MockClient on, String userId) => when(
    on.getRoomStateWithKey(roomId, consentType, userId, format: Format.event),
  ).thenThrow(serverError('M_NOT_FOUND'));

  Map<String, Object?> yesToAssistant(Map<String, Object?> kept) => {
    'answers': {
      ...kept,
      assistant: {'accepted': true},
    },
    'assistant_id': assistant,
    'accepted': true,
    'ts': 9000,
  };

  void verifyWritten(Client on, String userId, Map<String, Object?> content) =>
      verify(
        on.setRoomStateWithKey(roomId, consentType, userId, content),
      ).called(1);

  void allowEveryAnswer(MockRoom target) =>
      when(target.canChangeStateEvent(consentType)).thenReturn(true);

  setUp(() {
    client = MockClient();
    room = MockRoom();
    states = {};
    saves = RoomSendQueueService();
    database = MockDatabaseApi();
    when(client.database).thenReturn(database);
    when(client.userID).thenReturn(me);
    when(client.isLogged()).thenReturn(true);
    when(client.getRoomById(roomId)).thenReturn(room);
    when(client.onSync).thenReturn(CachedStreamController<SyncUpdate>());
    when(
      client.onLoginStateChanged,
    ).thenReturn(CachedStreamController<LoginState>());
    when(room.id).thenReturn(roomId);
    when(room.client).thenReturn(client);
    when(room.encrypted).thenReturn(true);
    when(room.states).thenAnswer((_) => states);
    allowEveryAnswer(room);
    nothingSavedOnServer(client, me);
  });

  group('reading the room', () {
    const reader = RoomAssistantConsentReader();

    test('a standing request of another member waits for me', () {
      put(request());

      expect(reader.waitingCountOf(room), 1);
    });

    test('the request no longer waits once I answered', () {
      put(request());
      putAnswer(me, {
        'answers': {
          assistant: {'accepted': true},
        },
        'assistant_id': assistant,
        'accepted': true,
        'ts': 3000,
      }, 3000);

      expect(reader.waitingCountOf(room), 0);
    });

    test('a withdrawn request no longer waits', () {
      put(request(requested: false, ts: 4000));

      expect(reader.waitingCountOf(room), 0);
    });

    test('two assistants asked in one room both wait, each until answered', () {
      put(request());
      put(
        state(AssistantConsentContent.requestType, '@second:example.com', {
          'assistant_id': '@hermes_second:example.com',
          'requested': true,
        }, ts: 2500),
      );
      expect(reader.waitingCountOf(room), 2);

      putAnswer(me, {
        'answers': {
          assistant: {'accepted': true},
        },
      }, 3000);

      expect(reader.waitingCountOf(room), 1);
    });

    test('a client without a user id counts no waiting request', () {
      when(client.userID).thenReturn(null);
      states['app.twake.chat.assistant_request'] = {
        asker: state('app.twake.chat.assistant_request', asker, {
          'assistant_id': assistant,
          'requested': true,
        }, ts: 2000),
      };

      expect(reader.waitingCountOf(room), 0);
    });

    test('an unencrypted room asks nothing', () {
      when(room.encrypted).thenReturn(false);
      put(request());

      expect(reader.waitingCountOf(room), 0);
    });
  });

  group('saveAnswer', () {
    test(
      'keeps my other answers saved on the server that the room has not loaded',
      () async {
        savedOnServer(
          client,
          me,
          content: {
            'answers': {
              otherAssistant: {'accepted': true, 'ts': 1000},
            },
            'assistant_id': otherAssistant,
            'accepted': true,
            'ts': 1000,
          },
        );

        await save();

        verifyWritten(
          client,
          me,
          yesToAssistant({
            otherAssistant: {'accepted': true, 'ts': 1000},
          }),
        );
      },
    );

    test(
      'a second answer saved before the sync echo keeps the first',
      () async {
        when(
          client.setRoomStateWithKey(roomId, consentType, me, any),
        ).thenAnswer((invocation) async {
          savedOnServer(
            client,
            me,
            content: invocation.positionalArguments[3] as Map<String, Object?>,
            ts: 8000,
          );
          return '\$written';
        });

        await save(assistantId: otherAssistant);
        await save();

        verify(
          client.setRoomStateWithKey(roomId, consentType, me, {
            'answers': {
              otherAssistant: {'accepted': true, 'ts': 8000},
              assistant: {'accepted': true},
            },
            'assistant_id': assistant,
            'accepted': true,
            'ts': 9000,
          }),
        ).called(1);
      },
    );

    test(
      'an answer saved while another is in flight, from a rebuilt source, '
      'reads the room only after the first is written and keeps it',
      () async {
        final firstRead = Completer<Map<String, Object?>>();
        when(
          client.getRoomStateWithKey(
            roomId,
            consentType,
            me,
            format: Format.event,
          ),
        ).thenAnswer((_) => firstRead.future);
        when(
          client.setRoomStateWithKey(roomId, consentType, me, any),
        ).thenAnswer((invocation) async {
          savedOnServer(
            client,
            me,
            content: invocation.positionalArguments[3] as Map<String, Object?>,
            ts: 8000,
          );
          return '\$written';
        });

        final first = save(assistantId: otherAssistant);
        final second = save();
        await pumpEventQueue();
        firstRead.completeError(serverError('M_NOT_FOUND'));
        await Future.wait([first, second]);

        verify(
          client.setRoomStateWithKey(roomId, consentType, me, {
            'answers': {
              otherAssistant: {'accepted': true, 'ts': 8000},
              assistant: {'accepted': true},
            },
            'assistant_id': assistant,
            'accepted': true,
            'ts': 9000,
          }),
        ).called(1);
      },
    );

    test('an older flat answer to another assistant is kept', () async {
      savedOnServer(
        client,
        me,
        content: {'assistant_id': otherAssistant, 'accepted': true, 'ts': 1000},
      );

      await save();

      verifyWritten(
        client,
        me,
        yesToAssistant({
          otherAssistant: {'accepted': true, 'ts': 1500},
        }),
      );
    });

    test('no saved answer on the server writes only the new one', () async {
      await save();

      verifyWritten(client, me, yesToAssistant(const {}));
    });

    test(
      'an answer written by another member is never merged into mine',
      () async {
        savedOnServer(
          client,
          me,
          sender: asker,
          content: {
            'answers': {
              otherAssistant: {'accepted': true},
            },
          },
        );

        await save();

        verifyWritten(client, me, yesToAssistant(const {}));
      },
    );

    test(
      'a failed read of my saved answers throws answer failed and writes nothing',
      () async {
        when(
          client.getRoomStateWithKey(
            roomId,
            consentType,
            me,
            format: Format.event,
          ),
        ).thenThrow(serverError('M_LIMIT_EXCEEDED'));

        await expectLater(save(), throwsA(isA<AssistantConsentAnswerFailed>()));
        verifyNever(client.setRoomStateWithKey(any, any, any, any));
      },
    );

    test(
      'a saved state the server returns without its event fields throws answer failed',
      () async {
        when(
          client.getRoomStateWithKey(
            roomId,
            consentType,
            me,
            format: Format.event,
          ),
        ).thenAnswer((_) async => {'assistant_id': otherAssistant});

        await expectLater(save(), throwsA(isA<AssistantConsentAnswerFailed>()));
        verifyNever(client.setRoomStateWithKey(any, any, any, any));
      },
    );

    test('each account answers with its own client', () async {
      final second = MockClient();
      final secondRoom = MockRoom();
      const secondId = '@me2:example.com';
      when(second.userID).thenReturn(secondId);
      when(second.isLogged()).thenReturn(true);
      when(second.getRoomById(roomId)).thenReturn(secondRoom);
      when(secondRoom.client).thenReturn(second);
      when(secondRoom.encrypted).thenReturn(true);
      when(secondRoom.states).thenReturn({});
      allowEveryAnswer(secondRoom);
      nothingSavedOnServer(second, secondId);

      await save(userId: secondId, clients: [client, second]);

      verify(
        second.setRoomStateWithKey(roomId, consentType, secondId, any),
      ).called(1);
      verifyNever(client.setRoomStateWithKey(any, any, any, any));
    });

    test(
      'a room without the right to answer throws forbidden and writes nothing',
      () async {
        when(room.canChangeStateEvent(consentType)).thenReturn(false);

        await expectLater(
          save(),
          throwsA(isA<AssistantConsentAnswerForbidden>()),
        );
        verifyNever(client.setRoomStateWithKey(any, any, any, any));
      },
    );

    test('M_FORBIDDEN from the server throws forbidden', () async {
      when(client.setRoomStateWithKey(any, any, any, any)).thenThrow(
        MatrixException.fromJson({
          'errcode': 'M_FORBIDDEN',
          'error': 'You don\'t have permission to post that to the room.',
        }),
      );

      await expectLater(
        save(),
        throwsA(isA<AssistantConsentAnswerForbidden>()),
      );
    });

    test('another failure throws answer failed', () async {
      when(
        client.setRoomStateWithKey(any, any, any, any),
      ).thenThrow(const _OtherFailure());

      await expectLater(save(), throwsA(isA<AssistantConsentAnswerFailed>()));
    });

    for (final (name, errcode, extra) in [
      ('a rate limit', 'M_LIMIT_EXCEEDED', <String, Object?>{}),
      ('an unknown token', 'M_UNKNOWN_TOKEN', <String, Object?>{}),
      (
        'a soft logout',
        'M_UNKNOWN_TOKEN',
        <String, Object?>{'soft_logout': true},
      ),
    ]) {
      test('$name from the server throws answer failed', () async {
        when(client.setRoomStateWithKey(any, any, any, any)).thenThrow(
          MatrixException.fromJson({
            'errcode': errcode,
            'error': 'error',
            ...extra,
          }),
        );

        await expectLater(save(), throwsA(isA<AssistantConsentAnswerFailed>()));
      });
    }

    for (final (step, timeOut) in <(String, void Function(MockClient))>[
      (
        'read',
        (on) => when(
          on.getRoomStateWithKey(roomId, consentType, me, format: Format.event),
        ).thenThrow(TimeoutException('read')),
      ),
      (
        'write',
        (on) => when(
          on.setRoomStateWithKey(any, any, any, any),
        ).thenThrow(TimeoutException('write')),
      ),
    ]) {
      test('a timeout of the $step throws answer failed', () async {
        timeOut(client);

        await expectLater(save(), throwsA(isA<AssistantConsentAnswerFailed>()));
      });
    }

    test(
      'a save after a failed write under the same key still writes',
      () async {
        var writes = 0;
        when(
          client.setRoomStateWithKey(roomId, consentType, me, any),
        ).thenAnswer((_) async {
          writes++;
          if (writes == 1) throw serverError('M_LIMIT_EXCEEDED');
          return '\$written';
        });

        await expectLater(
          save(assistantId: otherAssistant),
          throwsA(isA<AssistantConsentAnswerFailed>()),
        );
        await save();

        verifyWritten(client, me, yesToAssistant(const {}));
      },
    );

    test(
      'a network failure of the read throws answer failed, writes nothing and '
      'logs no address, room or user',
      () async {
        Logs().outputEvents.clear();
        when(
          client.getRoomStateWithKey(
            roomId,
            consentType,
            me,
            format: Format.event,
          ),
        ).thenThrow(
          http.ClientException(
            'Connection refused',
            Uri.parse(
              'https://matrix.example.com/_matrix/client/v3/rooms/'
              '$roomId/state/$consentType/$me',
            ),
          ),
        );

        await expectLater(save(), throwsA(isA<AssistantConsentAnswerFailed>()));

        verifyNever(client.setRoomStateWithKey(any, any, any, any));
        final logged = Logs().outputEvents.single;
        expect(logged.title, 'AssistantConsentSourceImpl::saveAnswer failed');
        expect(logged.exception, isNull);
        expect(logged.stackTrace, isNotNull);
      },
    );

    test('a server error is logged by its errcode only', () async {
      Logs().outputEvents.clear();
      when(
        client.setRoomStateWithKey(any, any, any, any),
      ).thenThrow(serverError('M_LIMIT_EXCEEDED'));

      await expectLater(save(), throwsA(isA<AssistantConsentAnswerFailed>()));

      final logged = Logs().outputEvents.single;
      expect(
        logged.title,
        'AssistantConsentSourceImpl::saveAnswer failed: M_LIMIT_EXCEEDED',
      );
      expect(logged.exception, isNull);
      expect(logged.stackTrace, isNotNull);
    });

    test(
      'a save queued before the account logs out throws answer failed',
      () async {
        final firstRead = Completer<Map<String, Object?>>();
        when(
          client.getRoomStateWithKey(
            roomId,
            consentType,
            me,
            format: Format.event,
          ),
        ).thenAnswer((_) => firstRead.future);
        final loggedOut = Client('logged-out', database: MockDatabase());
        final first = save(assistantId: otherAssistant);
        final second = save();
        await pumpEventQueue();

        when(client.isLogged()).thenReturn(false);
        when(
          client.getRoomStateWithKey(
            roomId,
            consentType,
            me,
            format: Format.event,
          ),
        ).thenAnswer(
          (_) => loggedOut.getRoomStateWithKey(
            roomId,
            consentType,
            me,
            format: Format.event,
          ),
        );
        firstRead.completeError(serverError('M_UNKNOWN_TOKEN'));

        await Future.wait([
          expectLater(first, throwsA(isA<AssistantConsentAnswerFailed>())),
          expectLater(second, throwsA(isA<AssistantConsentAnswerFailed>())),
        ]);
      },
    );

    test('saves queued before the account logs out and in again throw answer '
        'failed and write nothing', () async {
      final firstRead = Completer<Map<String, Object?>>();
      when(client.deviceID).thenReturn('FIRSTDEVICE');
      when(
        client.getRoomStateWithKey(
          roomId,
          consentType,
          me,
          format: Format.event,
        ),
      ).thenAnswer((_) => firstRead.future);
      final first = save(assistantId: otherAssistant);
      final second = save();
      await pumpEventQueue();

      when(client.deviceID).thenReturn('NEXTDEVICE');
      firstRead.completeError(serverError('M_NOT_FOUND'));

      await Future.wait([
        expectLater(first, throwsA(isA<AssistantConsentAnswerFailed>())),
        expectLater(second, throwsA(isA<AssistantConsentAnswerFailed>())),
      ]);
      verify(
        client.getRoomStateWithKey(any, any, any, format: Format.event),
      ).called(1);
      verifyNever(client.setRoomStateWithKey(any, any, any, any));
    });

    test('an account that logs out during the read throws answer failed and '
        'writes nothing', () async {
      final read = Completer<Map<String, Object?>>();
      when(
        client.getRoomStateWithKey(
          roomId,
          consentType,
          me,
          format: Format.event,
        ),
      ).thenAnswer((_) => read.future);
      final saving = save();
      await pumpEventQueue();

      when(client.isLogged()).thenReturn(false);
      read.completeError(serverError('M_NOT_FOUND'));

      await expectLater(saving, throwsA(isA<AssistantConsentAnswerFailed>()));
      verifyNever(client.setRoomStateWithKey(any, any, any, any));
    });

    test('an unknown room throws room not found', () async {
      await expectLater(
        save(roomId: '!unknown:example.com'),
        throwsA(isA<AssistantConsentRoomNotFound>()),
      );
    });
  });

  group('loadStoredConsent', () {
    void storedBeforeTheyWereImportant(Future<List<Event>> Function() stored) =>
        when(
          database.getUnimportantRoomEventStatesForRoom(any, room),
        ).thenAnswer((_) => stored());

    Future<void> load({String roomId = roomId}) =>
        source().loadStoredConsent(userId: me, roomId: roomId);

    setUp(() {
      when(room.setState(any)).thenAnswer(
        (invocation) => put(invocation.positionalArguments.first as Event),
      );
      when(room.getState(any, any)).thenAnswer(
        (invocation) =>
            states[invocation.positionalArguments[0]]?[invocation
                .positionalArguments[1]],
      );
    });

    test('a request stored before its type was important is put in the room, '
        'and other stored states are left out', () async {
      final topic = state(EventTypes.RoomTopic, asker, {
        'topic': 'old',
      }, ts: 1000);
      storedBeforeTheyWereImportant(() async => [request(), topic]);

      await load();
      final first = await source()
          .watchConsent(userId: me, roomId: roomId)
          .first;

      expect(first.requests.single.requesterId, asker);
      expect(states[EventTypes.RoomTopic], isNull);
    });

    test('asks the database for every state except the important ones other '
        'than the request and the answers', () async {
      when(client.importantStateEvents).thenReturn({
        EventTypes.RoomPowerLevels,
        AssistantConsentContent.requestType,
        consentType,
      });

      await load();

      verify(
        database.getUnimportantRoomEventStatesForRoom([
          EventTypes.RoomPowerLevels,
        ], room),
      ).called(1);
    });

    test('a state the room already holds wins over the stored one', () async {
      put(request(requested: false, ts: 4000));
      storedBeforeTheyWereImportant(() async => [request()]);

      await load();
      final first = await source()
          .watchConsent(userId: me, roomId: roomId)
          .first;

      expect(first.requests, isEmpty);
    });

    test('a failed read of the stored states changes nothing and logs a fixed '
        'message without the exception', () async {
      Logs().outputEvents.clear();
      storedBeforeTheyWereImportant(
        () async => throw Exception('no state for $roomId of $me'),
      );

      await load();

      verifyNever(room.setState(any));
      final logged = Logs().outputEvents.single;
      expect(
        logged.title,
        'AssistantConsentSourceImpl::loadStoredConsent failed',
      );
      expect(logged.exception, isNull);
      expect(logged.stackTrace, isNotNull);
    });

    test('a stored row the SDK cannot decode is rethrown as its error and '
        'sets nothing', () async {
      Logs().outputEvents.clear();
      storedBeforeTheyWereImportant(
        () async => [
          Event.fromJson({
            'type': 1,
            'state_key': asker,
            'sender': asker,
            'content': <String, Object?>{},
          }, room),
        ],
      );

      await expectLater(load(), throwsA(isA<TypeError>()));

      verifyNever(room.setState(any));
      expect(Logs().outputEvents, isEmpty);
    });

    test('an unknown room throws room not found', () async {
      await expectLater(
        load(roomId: '!unknown:example.com'),
        throwsA(isA<AssistantConsentRoomNotFound>()),
      );
    });

    test('watching alone never reads the stored states', () async {
      storedBeforeTheyWereImportant(() async => [request()]);

      final first = await source()
          .watchConsent(userId: me, roomId: roomId)
          .first;

      expect(first.requests, isEmpty);
      verifyNever(database.getUnimportantRoomEventStatesForRoom(any, any));
      verifyNever(room.setState(any));
    });
  });

  group('watchConsent', () {
    test('an unencrypted room emits no request', () async {
      when(room.encrypted).thenReturn(false);
      put(request());

      final first = await source()
          .watchConsent(userId: me, roomId: roomId)
          .first;

      expect(first.requests, isEmpty);
    });

    test(
      'emits the consent now and again after a sync that changes it',
      () async {
        final updates = CachedStreamController<SyncUpdate>();
        when(client.onSync).thenReturn(updates);
        put(request());

        final emitted = <AssistantConsent>[];
        final subscription = source()
            .watchConsent(userId: me, roomId: roomId)
            .listen(emitted.add);
        await pumpEventQueue();
        put(request(requested: false, ts: 4000));
        updates.add(SyncUpdate(nextBatch: '1'));
        updates.add(SyncUpdate(nextBatch: '2'));
        await pumpEventQueue();
        await subscription.cancel();

        expect(emitted.map((consent) => consent.requests.length), [1, 0]);
      },
    );

    test('reads the room the client holds after a sync replaced it', () async {
      final updates = CachedStreamController<SyncUpdate>();
      when(client.onSync).thenReturn(updates);
      put(request());
      final replaced = MockRoom();
      when(replaced.client).thenReturn(client);
      when(replaced.encrypted).thenReturn(true);
      when(replaced.states).thenReturn({});

      final emitted = <AssistantConsent>[];
      final subscription = source()
          .watchConsent(userId: me, roomId: roomId)
          .listen(emitted.add);
      await pumpEventQueue();
      when(client.getRoomById(roomId)).thenReturn(replaced);
      updates.add(SyncUpdate(nextBatch: '1'));
      await pumpEventQueue();
      await subscription.cancel();

      expect(emitted.map((consent) => consent.requests.length), [1, 0]);
    });

    test('a room the client no longer holds errors and closes', () async {
      final updates = CachedStreamController<SyncUpdate>();
      when(client.onSync).thenReturn(updates);
      put(request());

      final expectation = expectLater(
        source().watchConsent(userId: me, roomId: roomId),
        emitsInOrder([
          isA<AssistantConsent>(),
          emitsError(isA<AssistantConsentRoomNotFound>()),
          emitsDone,
        ]),
      );
      await pumpEventQueue();
      when(client.getRoomById(roomId)).thenReturn(null);
      updates.add(SyncUpdate(nextBatch: '1'));

      await expectation;
    });

    test('an account that logs out with no sync after errors with room not '
        'found and closes', () async {
      final logins = CachedStreamController<LoginState>();
      when(client.onLoginStateChanged).thenReturn(logins);
      put(request());

      final expectation = expectLater(
        source().watchConsent(userId: me, roomId: roomId),
        emitsInOrder([
          isA<AssistantConsent>(),
          emitsError(isA<AssistantConsentRoomNotFound>()),
          emitsDone,
        ]),
      );
      await pumpEventQueue();
      when(client.userID).thenReturn(null);
      logins.add(LoginState.loggedOut);

      await expectation;
    });

    for (final (name, userId, roomId) in [
      ('an unknown room', me, '!unknown:example.com'),
      ('an unknown account', '@nobody:example.com', roomId),
    ]) {
      test('$name errors with room not found and closes', () async {
        await expectLater(
          source().watchConsent(userId: userId, roomId: roomId),
          emitsInOrder([
            emitsError(isA<AssistantConsentRoomNotFound>()),
            emitsDone,
          ]),
        );
      });
    }

    test('a paused watch whose room is gone stops listening to the syncs and '
        'survives the next ones', () async {
      final syncs = _Observed<SyncUpdate>();
      when(client.onSync).thenReturn(syncs);
      put(request());
      final subscription = source()
          .watchConsent(userId: me, roomId: roomId)
          .listen((_) {}, onError: (_) {});
      await pumpEventQueue();
      subscription.pause();

      when(client.getRoomById(roomId)).thenReturn(null);
      syncs._events.add(SyncUpdate(nextBatch: '1'));
      await pumpEventQueue();
      syncs._events.add(SyncUpdate(nextBatch: '2'));
      await pumpEventQueue();

      expect(syncs.isListened, isFalse);
      await subscription.cancel();
    });

    test('cancelling the watch stops listening to the syncs and the login '
        'state', () async {
      final syncs = _Observed<SyncUpdate>();
      final logins = _Observed<LoginState>();
      when(client.onSync).thenReturn(syncs);
      when(client.onLoginStateChanged).thenReturn(logins);

      final subscription = source()
          .watchConsent(userId: me, roomId: roomId)
          .listen((_) {});
      await pumpEventQueue();
      expect([syncs.isListened, logins.isListened], [isTrue, isTrue]);

      await subscription.cancel();

      expect([syncs.isListened, logins.isListened], [isFalse, isFalse]);
    });
  });
}
