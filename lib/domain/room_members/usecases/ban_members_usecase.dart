import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';

final class BanMembersUseCase {
  const BanMembersUseCase(this._repository);

  final RoomMembersRepository _repository;

  Future<void> execute({
    required String roomId,
    required List<String> userIds,
  }) async {
    final allowed = userIds
        .where((userId) => _repository.canBan(roomId: roomId, userId: userId))
        .toList();
    if (allowed.isEmpty && userIds.isNotEmpty) {
      throw const RoomMembersPermissionDeniedException();
    }
    final notBanned = userIds.where((id) => !allowed.contains(id)).toSet();
    try {
      await _repository.banMembers(roomId: roomId, userIds: allowed);
    } on RoomMembersNotBannedException catch (error) {
      notBanned.addAll(error.userIds);
    }
    if (notBanned.isNotEmpty) {
      throw RoomMembersNotBannedException(
        userIds.where(notBanned.contains).toList(),
      );
    }
  }
}
