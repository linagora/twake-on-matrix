import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source_impl.dart';
import 'package:twake_chat/data/assistant_consent/models/assistant_consent_content.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/exceptions/assistant_consent_exception.dart';

import 'assistant_consent_source_impl_test.mocks.dart';

class _OtherFailure implements Exception {
  const _OtherFailure();
}

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<Room>()])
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
  late Map<String, Map<String, StrippedStateEvent>> states;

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
      AssistantConsentSourceImpl(clients ?? [client], now: () => now);

  Future<void> save({
    String userId = me,
    String roomId = roomId,
    List<Client>? clients,
  }) => source(clients: clients).saveAnswer(
    userId: userId,
    roomId: roomId,
    assistantId: assistant,
    accepted: true,
  );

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
    when(client.userID).thenReturn(me);
    when(client.getRoomById(roomId)).thenReturn(room);
    when(client.onSync).thenReturn(CachedStreamController<SyncUpdate>());
    when(room.id).thenReturn(roomId);
    when(room.client).thenReturn(client);
    when(room.encrypted).thenReturn(true);
    when(room.states).thenAnswer((_) => states);
    allowEveryAnswer(room);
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

    test('an unencrypted room asks nothing', () {
      when(room.encrypted).thenReturn(false);
      put(request());

      expect(reader.waitingCountOf(room), 0);
    });
  });

  group('saveAnswer', () {
    test(
      'writes my answer under my user id and keeps my other answers',
      () async {
        put(request());
        putAnswer(me, {
          'answers': {
            otherAssistant: {'accepted': true, 'ts': 1000},
          },
          'assistant_id': otherAssistant,
          'accepted': true,
          'ts': 1000,
        }, 1500);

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

    test('an older flat answer to another assistant is kept', () async {
      putAnswer(me, {
        'assistant_id': otherAssistant,
        'accepted': true,
        'ts': 1000,
      }, 1500);

      await save();

      verifyWritten(
        client,
        me,
        yesToAssistant({
          otherAssistant: {'accepted': true, 'ts': 1500},
        }),
      );
    });

    test('an answer of another member is never merged into mine', () async {
      putAnswer(asker, {
        'answers': {
          otherAssistant: {'accepted': true},
        },
      }, 1500);

      await save();

      verifyWritten(client, me, yesToAssistant(const {}));
    });

    test('each account answers with its own client', () async {
      final second = MockClient();
      final secondRoom = MockRoom();
      const secondId = '@me2:example.com';
      when(second.userID).thenReturn(secondId);
      when(second.getRoomById(roomId)).thenReturn(secondRoom);
      when(secondRoom.client).thenReturn(second);
      when(secondRoom.encrypted).thenReturn(true);
      when(secondRoom.states).thenReturn({});
      allowEveryAnswer(secondRoom);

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

    test('an unknown room throws room not found', () async {
      await expectLater(
        save(roomId: '!unknown:example.com'),
        throwsA(isA<AssistantConsentRoomNotFound>()),
      );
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
  });
}
