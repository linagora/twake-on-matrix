import 'package:twake_chat/data/room_members/datasources/room_members_datasource.dart';
import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';

final class RoomMembersRepositoryImpl implements RoomMembersRepository {
  const RoomMembersRepositoryImpl(this._datasource);

  final RoomMembersDatasource _datasource;

  @override
  Future<void> setPowerLevel({
    required String roomId,
    required String userId,
    required int powerLevel,
  }) => _datasource.setPowerLevel(
    roomId: roomId,
    userId: userId,
    powerLevel: powerLevel,
  );

  @override
  Future<void> banMembers({
    required String roomId,
    required List<String> userIds,
  }) => _datasource.banMembers(roomId: roomId, userIds: userIds);

  @override
  Future<void> removeMember({required String roomId, required String userId}) =>
      _datasource.removeMember(roomId: roomId, userId: userId);

  @override
  bool canBan({required String roomId, required String userId}) =>
      _datasource.canBan(roomId: roomId, userId: userId);

  @override
  Future<void> unbanMember({required String roomId, required String userId}) =>
      _datasource.unbanMember(roomId: roomId, userId: userId);

  @override
  Future<void> transferOwnership({
    required String roomId,
    required String userId,
  }) => _datasource.transferOwnership(roomId: roomId, userId: userId);
}
