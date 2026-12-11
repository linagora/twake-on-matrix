import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/saved_messages_room/datasources_impl/saved_messages_room_datasource_impl.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';

import 'saved_messages_room_datasource_impl_test.mocks.dart';

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<Room>()])
void main() {
  const type = SavedMessagesRoomDatasourceImpl.accountDataType;
  const notesType = SavedMessagesRoomDatasourceImpl.roomType;
  const roomId = '!saved:server';
  const userId = '@me:server';
  final avatar = Uri.parse('mxc://server/me');

  late MockClient client;
  late Map<String, Room> knownRooms;
  late Map<String, BasicEvent> syncedAccountData;
  late CachedStreamController<SyncUpdate> syncs;
  late SavedMessagesRoomDatasourceImpl datasource;

  Room roomWith(
    Membership membership, {
    String id = roomId,
    String? roomType = notesType,
    int createdAt = 0,
  }) {
    final room = MockRoom();
    when(room.id).thenReturn(id);
    when(room.membership).thenReturn(membership);
    when(room.getState(EventTypes.RoomCreate)).thenReturn(
      Event(
        content: {'type': ?roomType},
        type: EventTypes.RoomCreate,
        eventId: '\$create$id',
        senderId: userId,
        originServerTs: DateTime.fromMillisecondsSinceEpoch(createdAt),
        stateKey: '',
        room: room,
      ),
    );
    return room;
  }

  MatrixException matrixError(MatrixError error) =>
      MatrixException.fromJson({'errcode': error.name, 'error': ''});

  void storeOnServer(Map<String, Object?> content) => when(
    client.getAccountData(userId, type),
  ).thenAnswer((_) async => content);

  void joinOnServer(Membership membership, {String? roomType = notesType}) {
    when(
      client.getRoomStateWithKey(roomId, EventTypes.RoomCreate, ''),
    ).thenAnswer((_) async => {'type': ?roomType});
    when(
      client.getRoomStateWithKey(roomId, EventTypes.RoomMember, userId),
    ).thenAnswer((_) async => {'membership': membership.name});
  }

  void holdMessages(String id, {required bool hasMessage, String? end}) =>
      when(
        client.getRoomEvents(
          id,
          Direction.b,
          limit: anyNamed('limit'),
          filter: anyNamed('filter'),
        ),
      ).thenAnswer(
        (_) async => GetRoomEventsResponse(
          start: '',
          end: end,
          chunk: [
            if (hasMessage)
              MatrixEvent(
                type: EventTypes.Encrypted,
                content: {},
                senderId: userId,
                eventId: '\$message',
                originServerTs: DateTime(2026),
              ),
          ],
        ),
      );

  setUp(() {
    client = MockClient();
    knownRooms = {};
    syncedAccountData = {};
    syncs = CachedStreamController<SyncUpdate>();
    when(client.userID).thenReturn(userId);
    when(client.roomsLoading).thenAnswer((_) async {});
    when(client.accountData).thenReturn(syncedAccountData);
    when(client.onSync).thenReturn(syncs);
    when(
      client.getRoomById(any),
    ).thenAnswer((call) => knownRooms[call.positionalArguments.first]);
    when(client.rooms).thenAnswer((_) => knownRooms.values.toList());
    when(
      client.fetchOwnProfile(),
    ).thenAnswer((_) async => Profile(userId: userId, avatarUrl: avatar));
    when(
      client.getAccountData(any, any),
    ).thenAnswer((_) => Future.error(matrixError(MatrixError.M_NOT_FOUND)));
    when(
      client.getRoomStateWithKey(any, any, any),
    ).thenAnswer((_) => Future.error(matrixError(MatrixError.M_FORBIDDEN)));
    when(
      client.getRoomStateWithKey(roomId, EventTypes.RoomCreate, ''),
    ).thenAnswer((_) async => {'type': notesType});
    when(
      client.waitForRoomInSync(any, join: anyNamed('join')),
    ).thenAnswer((_) => Completer<SyncUpdate>().future);
    when(
      client.createRoom(
        preset: anyNamed('preset'),
        name: anyNamed('name'),
        creationContent: anyNamed('creationContent'),
        initialState: anyNamed('initialState'),
      ),
    ).thenAnswer((_) async => '!new:server');
    datasource = SavedMessagesRoomDatasourceImpl(
      client,
      syncTimeout: const Duration(milliseconds: 10),
    );
  });

  group('fetchRoomId', () {
    test('fetchRoomId_whenNothingIsStored_returnsNull', () async {
      expect(await datasource.fetchRoomId(), isNull);
    });

    test('fetchRoomId_whenARoomIsStored_returnsIt', () async {
      storeOnServer({'room_id': roomId});

      expect(await datasource.fetchRoomId(), roomId);
    });

    test('fetchRoomId_whenTheContentIsNotARoomId_returnsNull', () async {
      storeOnServer({'room_id': 'not a room'});

      expect(await datasource.fetchRoomId(), isNull);
    });

    test('fetchRoomId_whenTheServerFails_throwsATypedFailure', () async {
      when(
        client.getAccountData(userId, type),
      ).thenAnswer((_) => Future.error(Exception('offline')));

      await expectLater(
        datasource.fetchRoomId(),
        throwsA(isA<SavedMessagesRoomFailedException>()),
      );
    });
  });

  group('isUsable', () {
    test('isUsable_whenJoinedLocally_isTrue', () async {
      knownRooms[roomId] = roomWith(Membership.join);

      expect(await datasource.isUsable(roomId), isTrue);
    });

    test('isUsable_whenLeftLocally_isFalse', () async {
      knownRooms[roomId] = roomWith(Membership.leave);

      expect(await datasource.isUsable(roomId), isFalse);
    });

    test('isUsable_whenUnknownAndForbiddenOnServer_isFalse', () async {
      expect(await datasource.isUsable(roomId), isFalse);
    });

    test('isUsable_whenJoinedOnServerAndSynced_isTrue', () async {
      joinOnServer(Membership.join);
      when(client.waitForRoomInSync(roomId, join: true)).thenAnswer((_) async {
        knownRooms[roomId] = roomWith(Membership.join);
        return SyncUpdate(nextBatch: '');
      });

      expect(await datasource.isUsable(roomId), isTrue);
    });

    test('isUsable_whenSyncedDuringTheMembershipCheck_isTrue', () async {
      when(
        client.getRoomStateWithKey(roomId, EventTypes.RoomMember, userId),
      ).thenAnswer((_) async {
        knownRooms[roomId] = roomWith(Membership.join);
        return {'membership': Membership.join.name};
      });

      expect(await datasource.isUsable(roomId), isTrue);
      verifyNever(client.waitForRoomInSync(any, join: anyNamed('join')));
    });

    test(
      'isUsable_whenJoinedOnServerButNeverSynced_throwsATypedFailure',
      () async {
        joinOnServer(Membership.join);

        await expectLater(
          datasource.isUsable(roomId),
          throwsA(isA<SavedMessagesRoomFailedException>()),
        );
      },
    );

    test(
      'isUsable_whenTheMembershipCheckFailsTransiently_throwsATypedFailure',
      () async {
        when(
          client.getRoomStateWithKey(roomId, EventTypes.RoomMember, userId),
        ).thenAnswer((_) => Future.error(matrixError(MatrixError.M_UNKNOWN)));

        await expectLater(
          datasource.isUsable(roomId),
          throwsA(isA<SavedMessagesRoomFailedException>()),
        );
      },
    );

    test('isUsable_whenTheSyncedRoomIsNotANotesRoom_isFalse', () async {
      knownRooms[roomId] = roomWith(Membership.join, roomType: null);

      expect(await datasource.isUsable(roomId), isFalse);
    });

    test('isUsable_whenTheServerRoomIsNotANotesRoom_isFalse', () async {
      joinOnServer(Membership.join, roomType: 'm.space');

      expect(await datasource.isUsable(roomId), isFalse);
      verifyNever(
        client.getRoomStateWithKey(roomId, EventTypes.RoomMember, userId),
      );
    });

    test('isUsable_whenLeftOnServer_isFalse', () async {
      joinOnServer(Membership.leave);

      expect(await datasource.isUsable(roomId), isFalse);
    });
  });

  test(
    'createRoom_always_createsAnEncryptedPrivateNotesRoomWithMyAvatar',
    () async {
      knownRooms['!new:server'] = roomWith(Membership.join, id: '!new:server');

      final created = await datasource.createRoom(name: 'Saved messages');

      expect(created, '!new:server');
      final call = verify(
        client.createRoom(
          preset: CreateRoomPreset.privateChat,
          name: 'Saved messages',
          creationContent: {'type': notesType},
          initialState: captureAnyNamed('initialState'),
        ),
      )..called(1);
      final state = call.captured.single as List<StateEvent>;
      expect(
        {for (final event in state) event.type: event.content},
        {
          EventTypes.Encryption: {'algorithm': 'm.megolm.v1.aes-sha2'},
          EventTypes.RoomAvatar: {'url': 'mxc://server/me'},
        },
      );
    },
  );

  test('createRoom_withoutAProfile_createsItWithoutAvatar', () async {
    knownRooms['!new:server'] = roomWith(Membership.join, id: '!new:server');
    when(
      client.fetchOwnProfile(),
    ).thenAnswer((_) => Future.error(matrixError(MatrixError.M_UNKNOWN)));

    await datasource.createRoom(name: 'Saved messages');

    final call = verify(
      client.createRoom(
        preset: anyNamed('preset'),
        name: anyNamed('name'),
        creationContent: anyNamed('creationContent'),
        initialState: captureAnyNamed('initialState'),
      ),
    );
    final state = call.captured.single as List<StateEvent>;
    expect(state.map((event) => event.type), [EventTypes.Encryption]);
  });

  group('findOldestRoom', () {
    test(
      'findOldestRoom_withNotesRoomsMadeElsewhere_returnsTheOldest',
      () async {
        knownRooms
          ..['!web:server'] = roomWith(
            Membership.join,
            id: '!web:server',
            createdAt: 100,
          )
          ..['!older:server'] = roomWith(
            Membership.join,
            id: '!older:server',
            createdAt: 50,
          )
          ..['!left:server'] = roomWith(
            Membership.leave,
            id: '!left:server',
            createdAt: 10,
          )
          ..['!group:server'] = roomWith(
            Membership.join,
            id: '!group:server',
            roomType: null,
            createdAt: 1,
          );

        expect(await datasource.findOldestRoom(), '!older:server');
      },
    );

    test('findOldestRoom_withoutNotesRoom_returnsNull', () async {
      knownRooms['!group:server'] = roomWith(
        Membership.join,
        id: '!group:server',
        roomType: null,
      );

      expect(await datasource.findOldestRoom(), isNull);
    });
  });

  test(
    'leaveEmptyDuplicates_afterARace_leavesOnlyTheEmptyOtherRooms',
    () async {
      knownRooms
        ..[roomId] = roomWith(Membership.join)
        ..['!empty:server'] = roomWith(Membership.join, id: '!empty:server')
        ..['!written:server'] = roomWith(
          Membership.join,
          id: '!written:server',
        );
      holdMessages('!empty:server', hasMessage: false);
      holdMessages('!written:server', hasMessage: true);

      await datasource.leaveEmptyDuplicates(roomId);

      verify(client.leaveRoom('!empty:server')).called(1);
      verifyNever(client.leaveRoom('!written:server'));
      verifyNever(client.leaveRoom(roomId));
    },
  );

  test(
    'leaveEmptyDuplicates_whenAnEmptyPageHasMoreHistory_keepsTheRoom',
    () async {
      knownRooms['!paged:server'] = roomWith(
        Membership.join,
        id: '!paged:server',
      );
      holdMessages('!paged:server', hasMessage: false, end: 't42');

      await datasource.leaveEmptyDuplicates(roomId);

      verifyNever(client.leaveRoom(any));
    },
  );

  test(
    'leaveEmptyDuplicates_whenAnotherDeviceJustCreatedIt_keepsTheRoom',
    () async {
      knownRooms['!fresh:server'] = roomWith(
        Membership.join,
        id: '!fresh:server',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
      holdMessages('!fresh:server', hasMessage: false);

      await datasource.leaveEmptyDuplicates(roomId);

      verifyNever(client.leaveRoom(any));
    },
  );

  test('leaveEmptyDuplicates_whenTheServerFails_neverThrows', () async {
    knownRooms['!other:server'] = roomWith(
      Membership.join,
      id: '!other:server',
    );
    when(
      client.getRoomEvents(
        any,
        any,
        limit: anyNamed('limit'),
        filter: anyNamed('filter'),
      ),
    ).thenAnswer((_) => Future.error(matrixError(MatrixError.M_UNKNOWN)));

    await datasource.leaveEmptyDuplicates(roomId);

    verifyNever(client.leaveRoom(any));
  });

  test('createRoom_whenTheRoomNeverSyncs_discardsItAndThrows', () async {
    await expectLater(
      datasource.createRoom(name: 'Saved messages'),
      throwsA(isA<SavedMessagesRoomFailedException>()),
    );
    verifyInOrder([
      client.leaveRoom('!new:server'),
      client.forgetRoom('!new:server'),
    ]);
  });

  test('saveRoomId_always_writesTheRoomIdUnderTheWebKey', () async {
    await datasource.saveRoomId(roomId);

    expect(type, 'app.twake.chat.notes_room');
    expect(notesType, 'app.twake.chat.notes');

    verify(client.setAccountData(userId, type, {'room_id': roomId})).called(1);
  });

  test('discardRoom_always_leavesThenForgets', () async {
    await datasource.discardRoom(roomId);

    verifyInOrder([client.leaveRoom(roomId), client.forgetRoom(roomId)]);
  });

  test('watchRoomId_whenTheAccountDataSyncs_emitsTheNewRoom', () async {
    final emitted = <String?>[];
    final subscription = datasource.watchRoomId().listen(emitted.add);
    await pumpEventQueue();

    final event = BasicEvent(type: type, content: {'room_id': roomId});
    syncedAccountData[type] = event;
    syncs
      ..add(SyncUpdate(nextBatch: '', accountData: [event]))
      ..add(SyncUpdate(nextBatch: ''));
    await pumpEventQueue();
    await subscription.cancel();

    expect(emitted, [null, roomId]);
  });

  test('anyCall_withoutAccount_throwsNoAccount', () async {
    const noAccount = SavedMessagesRoomDatasourceImpl(null);

    await expectLater(
      noAccount.fetchRoomId(),
      throwsA(isA<SavedMessagesRoomNoAccountException>()),
    );
  });
}
