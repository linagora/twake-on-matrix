import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/room_members/datasources/room_members_datasource.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';

final class RoomMembersDatasourceImpl implements RoomMembersDatasource {
  const RoomMembersDatasourceImpl(this._client);

  final Client? _client;

  @override
  Future<void> setPowerLevel({
    required String roomId,
    required String userId,
    required int powerLevel,
  }) => _guard(() => _room(roomId).setPower(userId, powerLevel));

  @override
  Future<void> banMembers({
    required String roomId,
    required List<String> userIds,
  }) async {
    final room = _room(roomId);
    final notBanned = <String>[];
    for (final userId in userIds) {
      try {
        await _guard(() => room.ban(userId));
      } on RoomMembersException {
        notBanned.add(userId);
      }
    }
    if (notBanned.isNotEmpty) throw RoomMembersNotBannedException(notBanned);
  }

  @override
  bool canBan({required String roomId, required String userId}) =>
      _room(roomId).unsafeGetUserFromMemoryOrFallback(userId).canBan;

  @override
  Future<void> unbanMember({required String roomId, required String userId}) =>
      _guard(() => _room(roomId).unban(userId));

  Room _room(String roomId) {
    final client = _client;
    if (client == null) {
      throw const RoomMembersFailedException('No active Matrix client');
    }
    final room = client.getRoomById(roomId);
    if (room == null) throw RoomMembersFailedException('Unknown room $roomId');
    return room;
  }

  static Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on RoomMembersException {
      rethrow;
    } on MatrixException catch (e, s) {
      if (e.error == MatrixError.M_FORBIDDEN) {
        Logs().w('RoomMembersDatasourceImpl: forbidden', e, s);
        Error.throwWithStackTrace(
          const RoomMembersPermissionDeniedException(),
          s,
        );
      }
      Logs().e('RoomMembersDatasourceImpl: Matrix error', e, s);
      Error.throwWithStackTrace(RoomMembersFailedException(e.toString()), s);
    } on Exception catch (e, s) {
      Logs().e('RoomMembersDatasourceImpl: failed', e, s);
      Error.throwWithStackTrace(RoomMembersFailedException(e.toString()), s);
    }
  }
}
