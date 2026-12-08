import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/saved_messages_room/datasources/saved_messages_room_datasource.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';

class SavedMessagesRoomDatasourceImpl implements SavedMessagesRoomDatasource {
  const SavedMessagesRoomDatasourceImpl(
    this._client, {
    this.syncTimeout = const Duration(seconds: 10),
  });

  static const accountDataType = 'app.twake.chat.saved_messages_room';
  static const _roomIdKey = 'room_id';
  static const _notAMember = {MatrixError.M_FORBIDDEN, MatrixError.M_NOT_FOUND};

  final Client? _client;
  final Duration syncTimeout;

  Client get _requireClient =>
      _client ?? (throw const SavedMessagesRoomNoAccountException());

  String get _requireUserId =>
      _requireClient.userID ??
      (throw const SavedMessagesRoomNoAccountException());

  @override
  Stream<String?> watchRoomId() => _watch().distinct();

  Stream<String?> _watch() async* {
    final client = _client;
    if (client == null) {
      yield null;
      return;
    }
    await client.accountDataLoading?.then((_) {}, onError: (_) {});
    yield _syncedRoomId(client);
    yield* client.onSync.stream
        .where(_isRoomIdUpdate)
        .map((_) => _syncedRoomId(client));
  }

  @override
  Future<String?> fetchRoomId() => _guard('fetchRoomId', () async {
    try {
      final content = await _requireClient.getAccountData(
        _requireUserId,
        accountDataType,
      );
      return _roomIdOf(content);
    } on MatrixException catch (exception) {
      if (exception.error == MatrixError.M_NOT_FOUND) return null;
      rethrow;
    }
  });

  @override
  Future<bool> isUsable(String roomId) => _guard('isUsable', () async {
    final client = _requireClient;
    await client.roomsLoading;
    final room = client.getRoomById(roomId);
    if (room != null) return room.membership == Membership.join;
    if (!await _isJoinedOnServer(client, roomId)) return false;
    if (client.getRoomById(roomId) == null) {
      await client.waitForRoomInSync(roomId, join: true).timeout(syncTimeout);
    }
    return client.getRoomById(roomId)?.membership == Membership.join;
  });

  @override
  Future<String> createRoom({required String name}) => _guard(
    'createRoom',
    () async {
      final client = _requireClient;
      final roomId = await client.createGroupChat(
        groupName: name,
        enableEncryption: true,
        preset: CreateRoomPreset.privateChat,
        waitForSync: false,
      );
      if (client.getRoomById(roomId) != null) return roomId;
      try {
        await client.waitForRoomInSync(roomId, join: true).timeout(syncTimeout);
      } on TimeoutException {
        await discardRoom(roomId);
        rethrow;
      }
      return roomId;
    },
  );

  @override
  Future<void> saveRoomId(String roomId) => _guard(
    'saveRoomId',
    () => _requireClient.setAccountData(_requireUserId, accountDataType, {
      _roomIdKey: roomId,
    }),
  );

  @override
  Future<void> discardRoom(String roomId) async {
    try {
      final client = _requireClient;
      await client.leaveRoom(roomId);
      await client.forgetRoom(roomId);
    } on Exception catch (exception, stackTrace) {
      Logs().w(
        'SavedMessagesRoomDatasourceImpl: $roomId not discarded',
        exception,
        stackTrace,
      );
    }
  }

  Future<bool> _isJoinedOnServer(Client client, String roomId) async {
    try {
      final member = await client.getRoomStateWithKey(
        roomId,
        EventTypes.RoomMember,
        _requireUserId,
      );
      return member['membership'] == Membership.join.name;
    } on MatrixException catch (exception) {
      if (_notAMember.contains(exception.error)) return false;
      rethrow;
    }
  }

  Future<T> _guard<T>(String operation, Future<T> Function() action) async {
    try {
      return await action();
    } on SavedMessagesRoomException {
      rethrow;
    } on Exception catch (exception, stackTrace) {
      Logs().w(
        'SavedMessagesRoomDatasourceImpl::$operation',
        exception,
        stackTrace,
      );
      throw SavedMessagesRoomFailedException(exception);
    }
  }

  String? _syncedRoomId(Client client) =>
      _roomIdOf(client.accountData[accountDataType]?.content);

  String? _roomIdOf(Map<String, Object?>? content) {
    final roomId = content?[_roomIdKey];
    return roomId is String && roomId.startsWith('!') ? roomId : null;
  }

  bool _isRoomIdUpdate(SyncUpdate update) =>
      update.accountData?.any((data) => data.type == accountDataType) ?? false;
}
