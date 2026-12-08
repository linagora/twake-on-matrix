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
  const roomId = '!saved:server';
  const userId = '@me:server';

  late MockClient client;
  late Map<String, Room> knownRooms;
  late Map<String, BasicEvent> syncedAccountData;
  late CachedStreamController<SyncUpdate> syncs;
  late SavedMessagesRoomDatasourceImpl datasource;

  Room roomWith(Membership membership) {
    final room = MockRoom();
    when(room.membership).thenReturn(membership);
    return room;
  }

  MatrixException matrixError(MatrixError error) =>
      MatrixException.fromJson({'errcode': error.name, 'error': ''});

  void storeOnServer(Map<String, Object?> content) => when(
    client.getAccountData(userId, type),
  ).thenAnswer((_) async => content);

  void joinOnServer(Membership membership) => when(
    client.getRoomStateWithKey(roomId, EventTypes.RoomMember, userId),
  ).thenAnswer((_) async => {'membership': membership.name});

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
    when(
      client.getAccountData(any, any),
    ).thenAnswer((_) => Future.error(matrixError(MatrixError.M_NOT_FOUND)));
    when(
      client.getRoomStateWithKey(any, any, any),
    ).thenAnswer((_) => Future.error(matrixError(MatrixError.M_FORBIDDEN)));
    when(
      client.waitForRoomInSync(any, join: anyNamed('join')),
    ).thenAnswer((_) => Completer<SyncUpdate>().future);
    when(
      client.createGroupChat(
        groupName: anyNamed('groupName'),
        enableEncryption: anyNamed('enableEncryption'),
        preset: anyNamed('preset'),
        waitForSync: anyNamed('waitForSync'),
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

    test('isUsable_whenLeftOnServer_isFalse', () async {
      joinOnServer(Membership.leave);

      expect(await datasource.isUsable(roomId), isFalse);
    });
  });

  test('createRoom_always_createsAnEncryptedPrivateRoomWithNoInvite', () async {
    knownRooms['!new:server'] = roomWith(Membership.join);

    final created = await datasource.createRoom(name: 'Saved messages');

    expect(created, '!new:server');
    verify(
      client.createGroupChat(
        groupName: 'Saved messages',
        enableEncryption: true,
        preset: CreateRoomPreset.privateChat,
        waitForSync: false,
      ),
    ).called(1);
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

  test('saveRoomId_always_writesTheRoomIdUnderTheTwakeType', () async {
    await datasource.saveRoomId(roomId);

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
