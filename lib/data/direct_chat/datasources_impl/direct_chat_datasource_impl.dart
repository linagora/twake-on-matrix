import 'dart:math';

import 'package:twake_chat/domain/direct_chat/exceptions/find_direct_chat_exception.dart';
import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/direct_chat/datasources/direct_chat_datasource.dart';
import 'package:twake_chat/domain/direct_chat/entities/gone_direct_chats.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/create_direct_chat_exception.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';

/// Creates the direct chat by hand instead of `client.startDirectChat()` to
/// recover from a failure by leaving the room, to handle an existing room in
/// each membership state, and to control the encryption and creation
/// parameters. Keep it aligned with the SDK's `startDirectChat` where possible.
class DirectChatDatasourceImpl implements DirectChatDatasource {
  const DirectChatDatasourceImpl(this._client, {this.onForgotten});

  static const _creationIdKey = 'app.twake.chat.creation_id';
  static const _lookupTimeout = Duration(seconds: 10);
  static final _random = Random.secure();

  final Client? _client;
  final Future<void> Function(Client client, String roomId)? onForgotten;

  Client get _requireClient =>
      _client ?? (throw StateError('No active Matrix client'));

  @override
  Future<String> createDirectChat({required String contactMxId}) async {
    final client = _requireClient;
    await _checkProfile(client, contactMxId);

    try {
      return await _joinExistingOrCreate(client, contactMxId);
    } on Exception catch (e, s) {
      Logs().e('DirectChatDatasourceImpl::createDirectChat() failed', e, s);
      throw CreateDirectChatFailedException(e);
    }
  }

  Future<String> _joinExistingOrCreate(
    Client client,
    String contactMxId,
  ) async {
    final existingRoomId = await _joinExistingDirectChat(client, contactMxId);
    if (existingRoomId != null) return existingRoomId;
    return _createNewDirectChat(client, contactMxId);
  }

  /// Leaves the created room on any failure, so it does not leak. The error
  /// is rethrown as is: an Exception is wrapped by the caller, an Error (G4)
  /// is not.
  Future<String> _createNewDirectChat(Client client, String contactMxId) async {
    final creationId = _newCreationId();
    String? roomId;
    try {
      // The invite is part of the createRoom payload so the server sees an
      // is_direct room with two parties from the start; a separate inviteUser
      // call can make some homeservers treat the room as a group.
      // https://spec.matrix.org/v1.11/client-server-api/#post_matrixclientv3createroom
      roomId = await client.createRoom(
        invite: [contactMxId],
        isDirect: true,
        preset: CreateRoomPreset.trustedPrivateChat,
        creationContent: {_creationIdKey: creationId},
      );
      await _awaitRoomInSync(client, roomId);
      // Both sides must recognise the room as a DM:
      // https://spec.matrix.org/v1.11/client-server-api/#mdirect
      await Room(id: roomId, client: client).addToDirectChat(contactMxId);
      return roomId;
    } catch (_) {
      roomId ??= await _findCreatedRoom(client, creationId);
      if (roomId != null) await _cleanUp(client, roomId);
      rethrow;
    }
  }

  static String _newCreationId() =>
      List.generate(16, (_) => _random.nextInt(36).toRadixString(36)).join();

  Future<String?> _findCreatedRoom(Client client, String creationId) async {
    try {
      return await _searchJoinedRooms(
        client,
        creationId,
      ).timeout(_lookupTimeout);
    } catch (e, s) {
      Logs().w('DirectChatDatasourceImpl: created room lookup failed', e, s);
      return null;
    }
  }

  Future<String?> _searchJoinedRooms(Client client, String creationId) async {
    for (final room in client.rooms) {
      final creation = room.getState(EventTypes.RoomCreate)?.content;
      if (creation?[_creationIdKey] == creationId) return room.id;
    }
    for (final roomId in await client.getJoinedRooms()) {
      if (await _creationIdOf(client, roomId) == creationId) return roomId;
    }
    return null;
  }

  Future<Object?> _creationIdOf(Client client, String roomId) async {
    try {
      final creation =
          client
              .getRoomById(roomId)
              ?.getState(EventTypes.RoomCreate)
              ?.content ??
          await client.getRoomStateWithKey(roomId, EventTypes.RoomCreate, '');
      return creation[_creationIdKey];
    } catch (e, s) {
      Logs().w('DirectChatDatasourceImpl: room creation lookup failed', e, s);
      return null;
    }
  }

  Future<void> _awaitRoomInSync(Client client, String roomId) async {
    await client.waitForRoomInSync(roomId, join: true);
    if (client.getRoomById(roomId) == null) {
      throw Exception('Room not synced after waitForRoomInSync');
    }
  }

  @override
  bool isUsableDirectChat({
    required String roomId,
    required String contactMxId,
  }) {
    final room = _requireClient.getRoomById(roomId);
    if (room == null) return false;
    if (room.isUsableDirectChatWith(contactMxId)) return true;
    Logs().w(
      'DirectChatDatasourceImpl: refusing non-matching room '
      'intended=$contactMxId room=${room.id} '
      'isDirect=${room.isDirectChat} '
      'peer=${room.directChatMatrixID} '
      'joined=${room.summary.mJoinedMemberCount}',
    );
    return false;
  }

  @override
  String? findDirectChat({required String contactMxId}) {
    final client = _requireClient;
    final roomId = client.getDirectChatFromUserId(contactMxId);
    final room = roomId == null ? null : client.getRoomById(roomId);
    if (room != null && _isLiveWith(room, contactMxId)) return roomId;
    // The SDK picks the most recent room: a left one can hide a live one.
    return _joinedDirectChats(
      client,
      contactMxId,
    ).firstWhereOrNull((room) => _isLiveWith(room, contactMxId))?.id;
  }

  @override
  String? findGoneDirectChat({required String contactMxId}) =>
      _joinedDirectChats(
        _requireClient,
        contactMxId,
      ).firstWhereOrNull((room) => _isGoneWith(room, contactMxId))?.id;

  @override
  Future<bool> inviteBack({
    required String roomId,
    required String contactMxId,
  }) async {
    try {
      await _requireClient.inviteUser(roomId, contactMxId);
      return true;
    } on MatrixException catch (e) {
      Logs().w('DirectChatDatasourceImpl: invite back refused', e);
      return false;
    } on Exception catch (e, s) {
      Logs().e('DirectChatDatasourceImpl: invite back failed', e, s);
      throw InviteBackFailedException(e);
    }
  }

  /// Asks the server: `Client.getUserProfile` may answer from its cache.
  @override
  Future<bool> isUnknownUser({required String contactMxId}) async {
    try {
      await _requireClient.request(
        RequestType.GET,
        '/client/v3/profile/${Uri.encodeComponent(contactMxId)}',
      );
      return false;
    } on MatrixException catch (e) {
      // Synapse answers a deactivated account with 404 M_UNKNOWN.
      return e.response?.statusCode == 404;
    } on Exception catch (e) {
      Logs().w('DirectChatDatasourceImpl: profile lookup failed', e);
      return false;
    }
  }

  @override
  bool isIgnoredUser({required String contactMxId}) =>
      _requireClient.ignoredUsers.contains(contactMxId);

  @override
  GoneDirectChats goneDirectChats() {
    final client = _client;
    if (client == null) return const GoneDirectChats();
    final goneRooms = <String>{};
    final gone = <String>{};
    final live = <String>{};
    // `Client.directChats` rebuilds the map at each call.
    client.directChats.forEach((userId, roomIds) {
      for (final room in _roomsOf(client, roomIds)) {
        if (_isGoneWith(room, userId)) {
          gone.add(userId);
          goneRooms.add(room.id);
        } else if ({
              Membership.join,
              Membership.invite,
            }.contains(room.membership) &&
            _isLiveWith(room, userId)) {
          live.add(userId);
        }
      }
    });
    return GoneDirectChats(peerIds: gone.difference(live), roomIds: goneRooms);
  }

  Iterable<Room> _roomsOf(Client client, List<String> roomIds) =>
      roomIds.map(client.getRoomById).nonNulls;

  Iterable<Room> _joinedDirectChats(Client client, String userId) => _roomsOf(
    client,
    client.directChats[userId] ?? const [],
  ).where((room) => room.membership == Membership.join);

  bool _isLiveWith(Room room, String userId) =>
      !room.isAbandonedDMRoom && room.isUsableDirectChatWith(userId);

  bool _isGoneWith(Room room, String userId) =>
      room.membership == Membership.join &&
      room.isAbandonedDMRoom &&
      room.directChatMatrixID == userId;

  /// A forbidden profile stops the creation. Any other Matrix error is logged
  /// and the creation goes on, as the contact may have no profile yet. A
  /// failure that is not a Matrix error (offline, timeout) is a typed failure.
  /// Profile lookup: https://spec.matrix.org/v1.11/client-server-api/#get_matrixclientv3profileuserid
  /// (403 `M_FORBIDDEN` when the server refuses to share the profile).
  Future<void> _checkProfile(Client client, String contactMxId) async {
    try {
      await client.getUserProfile(contactMxId);
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_FORBIDDEN) {
        throw const CreateDirectChatForbiddenException();
      }
      Logs().w('DirectChatDatasourceImpl: profile lookup failed', e);
    } on Exception catch (e, s) {
      Logs().e('DirectChatDatasourceImpl: profile lookup failed', e, s);
      throw CreateDirectChatFailedException(e);
    }
  }

  /// Returns the id of a usable joined direct chat, accepting a pending
  /// invite; null when a new room has to be created (no mapping, left room,
  /// abandoned room or a room that is not a DM with the contact).
  Future<String?> _joinExistingDirectChat(
    Client client,
    String contactMxId,
  ) async {
    final roomId = client.getDirectChatFromUserId(contactMxId);
    if (roomId == null) return null;
    final room = client.getRoomById(roomId);
    if (room == null || room.isAbandonedDMRoom) return null;
    if (!room.isUsableDirectChatWith(contactMxId)) {
      Logs().w(
        'DirectChatDatasourceImpl: ignoring invalid direct mapping '
        'contactMxId=$contactMxId roomId=$roomId '
        'isDirectChat=${room.isDirectChat} '
        'peer=${room.directChatMatrixID} '
        'joined=${room.summary.mJoinedMemberCount}',
      );
      return null;
    }
    if (room.membership == Membership.join) return roomId;
    if (room.membership != Membership.invite) return null;

    await room.join();
    await client.waitForRoomInSync(roomId, join: true);
    final joined = client.getRoomById(roomId);
    final usable =
        joined != null &&
        joined.membership == Membership.join &&
        joined.isUsableDirectChatWith(contactMxId);
    return usable ? roomId : null;
  }

  Future<void> _cleanUp(Client client, String roomId) async {
    try {
      await client.leaveRoom(roomId);
      await client.forgetRoom(roomId);
      await onForgotten?.call(client, roomId);
    } catch (e, s) {
      Logs().e('DirectChatDatasourceImpl: failed to clean up room', e, s);
    }
  }
}
