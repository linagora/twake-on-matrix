import 'dart:async';
import 'dart:convert';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/saved_messages_room/datasources/saved_messages_room_datasource.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/notes_room_extension.dart';

class SavedMessagesRoomDatasourceImpl implements SavedMessagesRoomDatasource {
  const SavedMessagesRoomDatasourceImpl(
    this._client, {
    this.syncTimeout = const Duration(seconds: 10),
  });

  static const accountDataType = 'app.twake.chat.notes_room';
  static const roomType = NotesRoomExtension.type;
  static const _roomIdKey = 'room_id';
  static const _typeKey = 'type';
  static const _unknownCreation = 8640000000000000;
  static const _creationGrace = Duration(minutes: 10);
  static final _messagesFilter = jsonEncode({
    'types': [EventTypes.Message, EventTypes.Encrypted],
  });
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
    if (room != null) return _isNotesRoom(room);
    if (!await _isNotesRoomOnServer(client, roomId)) return false;
    if (client.getRoomById(roomId) == null) {
      await client.waitForRoomInSync(roomId, join: true).timeout(syncTimeout);
    }
    final synced = client.getRoomById(roomId);
    return synced != null && _isNotesRoom(synced);
  });

  @override
  Future<String?> findOldestRoom() => _guard('findOldestRoom', () async {
    final client = _requireClient;
    await client.roomsLoading;
    return _heldNotesRooms(client).firstOrNull?.id;
  });

  @override
  Future<String> createRoom({required String name}) => _guard(
    'createRoom',
    () async {
      final client = _requireClient;
      final avatarUrl = await _ownAvatarUrl(client);
      final roomId = await client.createRoom(
        preset: CreateRoomPreset.privateChat,
        name: name,
        creationContent: {_typeKey: roomType},
        initialState: [
          StateEvent(
            type: EventTypes.Encryption,
            content: {
              'algorithm': Client.supportedGroupEncryptionAlgorithms.first,
            },
          ),
          if (avatarUrl != null)
            StateEvent(
              type: EventTypes.RoomAvatar,
              content: {'url': avatarUrl.toString()},
            ),
        ],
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

  @override
  Future<void> leaveEmptyDuplicates(String keptRoomId) async {
    try {
      final client = _requireClient;
      for (final room in _heldNotesRooms(client)) {
        if (room.id == keptRoomId || _isFresh(room)) continue;
        if (!await _isEmpty(client, room.id)) continue;
        await discardRoom(room.id);
      }
    } on Exception catch (exception, stackTrace) {
      Logs().w(
        'SavedMessagesRoomDatasourceImpl: duplicates of $keptRoomId kept',
        exception,
        stackTrace,
      );
    }
  }

  List<Room> _heldNotesRooms(Client client) {
    final rooms = client.rooms.where(_isNotesRoom).toList();
    rooms.sort((a, b) => _createdAt(a).compareTo(_createdAt(b)));
    return rooms;
  }

  bool _isNotesRoom(Room room) =>
      room.membership == Membership.join && room.isNotesRoom;

  int _createdAt(Room room) => switch (room.getState(EventTypes.RoomCreate)) {
    final Event create => create.originServerTs.millisecondsSinceEpoch,
    _ => _unknownCreation,
  };

  // Another device may not have stored the room it just created yet.
  bool _isFresh(Room room) =>
      DateTime.now().millisecondsSinceEpoch - _createdAt(room) <
      _creationGrace.inMilliseconds;

  Future<bool> _isEmpty(Client client, String roomId) async {
    final page = await client.getRoomEvents(
      roomId,
      Direction.b,
      limit: 1,
      filter: _messagesFilter,
    );
    return page.chunk.isEmpty && page.end == null;
  }

  Future<Uri?> _ownAvatarUrl(Client client) async {
    try {
      return (await client.fetchOwnProfile()).avatarUrl;
    } on Exception catch (exception, stackTrace) {
      Logs().w(
        'SavedMessagesRoomDatasourceImpl: no avatar',
        exception,
        stackTrace,
      );
      return null;
    }
  }

  Future<bool> _isNotesRoomOnServer(Client client, String roomId) async {
    try {
      final create = await client.getRoomStateWithKey(
        roomId,
        EventTypes.RoomCreate,
        '',
      );
      if (create[_typeKey] != roomType) return false;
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
