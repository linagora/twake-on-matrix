import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/saved_messages_room/datasources_impl/saved_messages_room_datasource_impl.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';

class _FakeRoom extends Fake implements Room {
  _FakeRoom(this.id, this.membership);

  @override
  final String id;
  @override
  final Membership membership;
}

class _FakeClient extends Fake implements Client {
  final knownRooms = <String, Room>{};
  final serverMembership = <String, String>{};
  final syncedOnWait = <String, Room>{};
  Map<String, Object?>? serverAccountData;
  Object? accountDataError;
  final writes = <Map<String, Object?>>[];
  final calls = <String>[];
  Map<String, Object?>? createdEncryption;
  final _syncs = CachedStreamController<SyncUpdate>();

  @override
  final accountData = <String, BasicEvent>{};

  @override
  String? get userID => '@me:server';

  @override
  Future<void> get roomsLoading async {}

  @override
  Future<void>? get accountDataLoading async {}

  @override
  CachedStreamController<SyncUpdate> get onSync => _syncs;

  @override
  Room? getRoomById(String id) => knownRooms[id];

  @override
  Future<Map<String, Object?>> getAccountData(String userId, String type) {
    final error = accountDataError;
    if (error != null) return Future.error(error);
    final content = serverAccountData;
    if (content == null) {
      return Future.error(
        MatrixException.fromJson({'errcode': 'M_NOT_FOUND', 'error': ''}),
      );
    }
    return Future.value(content);
  }

  @override
  Future<void> setAccountData(
    String userId,
    String type,
    Map<String, Object?> content,
  ) async {
    calls.add('setAccountData:$type');
    writes.add(content);
  }

  @override
  Future<Map<String, Object?>> getRoomStateWithKey(
    String roomId,
    String eventType,
    String stateKey, {
    Format? format,
  }) async {
    final membership = serverMembership[roomId];
    if (membership == null) {
      throw MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': ''});
    }
    return {'membership': membership};
  }

  @override
  Future<SyncUpdate> waitForRoomInSync(
    String roomId, {
    bool join = false,
    bool invite = false,
    bool leave = false,
  }) {
    final room = syncedOnWait[roomId];
    if (room == null) return Completer<SyncUpdate>().future;
    knownRooms[roomId] = room;
    return Future.value(SyncUpdate(nextBatch: ''));
  }

  @override
  Future<String> createGroupChat({
    String? groupName,
    bool? enableEncryption,
    List<String>? invite,
    CreateRoomPreset preset = CreateRoomPreset.privateChat,
    List<StateEvent>? initialState,
    Visibility? visibility,
    HistoryVisibility? historyVisibility,
    bool waitForSync = true,
    bool groupCall = false,
    bool federated = true,
    Map<String, dynamic>? powerLevelContentOverride,
  }) async {
    calls.add(
      'createGroupChat:$groupName:$enableEncryption:${preset.name}:'
      '${invite ?? []}',
    );
    return '!new:server';
  }

  @override
  Future<void> leaveRoom(String roomId, {String? reason}) async =>
      calls.add('leave:$roomId');

  @override
  Future<void> forgetRoom(String roomId) async => calls.add('forget:$roomId');
}

void main() {
  const type = SavedMessagesRoomDatasourceImpl.accountDataType;
  const roomId = '!saved:server';

  late _FakeClient client;
  late SavedMessagesRoomDatasourceImpl datasource;

  setUp(() {
    client = _FakeClient();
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
      client.serverAccountData = {'room_id': roomId};

      expect(await datasource.fetchRoomId(), roomId);
    });

    test('fetchRoomId_whenTheContentIsNotARoomId_returnsNull', () async {
      client.serverAccountData = {'room_id': 'not a room'};

      expect(await datasource.fetchRoomId(), isNull);
    });

    test('fetchRoomId_whenTheServerFails_throwsATypedFailure', () async {
      client.accountDataError = Exception('offline');

      await expectLater(
        datasource.fetchRoomId(),
        throwsA(isA<SavedMessagesRoomFailedException>()),
      );
    });
  });

  group('isUsable', () {
    test('isUsable_whenJoinedLocally_isTrue', () async {
      client.knownRooms[roomId] = _FakeRoom(roomId, Membership.join);

      expect(await datasource.isUsable(roomId), isTrue);
    });

    test('isUsable_whenLeftLocally_isFalse', () async {
      client.knownRooms[roomId] = _FakeRoom(roomId, Membership.leave);

      expect(await datasource.isUsable(roomId), isFalse);
    });

    test('isUsable_whenUnknownAndForbiddenOnServer_isFalse', () async {
      expect(await datasource.isUsable(roomId), isFalse);
    });

    test('isUsable_whenJoinedOnServerAndSynced_isTrue', () async {
      client
        ..serverMembership[roomId] = 'join'
        ..syncedOnWait[roomId] = _FakeRoom(roomId, Membership.join);

      expect(await datasource.isUsable(roomId), isTrue);
    });

    test('isUsable_whenJoinedOnServerButNeverSynced_isFalse', () async {
      client.serverMembership[roomId] = 'join';

      expect(await datasource.isUsable(roomId), isFalse);
    });

    test('isUsable_whenLeftOnServer_isFalse', () async {
      client.serverMembership[roomId] = 'leave';

      expect(await datasource.isUsable(roomId), isFalse);
    });
  });

  test('createRoom_always_createsAnEncryptedPrivateRoomWithNoInvite', () async {
    final created = await datasource.createRoom(name: 'Saved messages');

    expect(created, '!new:server');
    expect(client.calls, [
      'createGroupChat:Saved messages:true:${CreateRoomPreset.privateChat.name}:[]',
    ]);
  });

  test('saveRoomId_always_writesTheRoomIdUnderTheTwakeType', () async {
    await datasource.saveRoomId(roomId);

    expect(client.calls, ['setAccountData:$type']);
    expect(client.writes, [
      {'room_id': roomId},
    ]);
  });

  test('discardRoom_always_leavesThenForgets', () async {
    await datasource.discardRoom(roomId);

    expect(client.calls, ['leave:$roomId', 'forget:$roomId']);
  });

  test('watchRoomId_whenTheAccountDataSyncs_emitsTheNewRoom', () async {
    final emitted = <String?>[];
    final subscription = datasource.watchRoomId().listen(emitted.add);
    await pumpEventQueue();

    client.accountData[type] = BasicEvent(
      type: type,
      content: {'room_id': roomId},
    );
    client.onSync.add(
      SyncUpdate(
        nextBatch: '',
        accountData: [
          BasicEvent(type: type, content: {'room_id': roomId}),
        ],
      ),
    );
    client.onSync.add(SyncUpdate(nextBatch: ''));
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
