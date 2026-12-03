import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';

final class UnbanMemberUseCase {
  const UnbanMemberUseCase(this._repository);

  final RoomMembersRepository _repository;

  Future<void> execute({required String roomId, required String userId}) async {
    if (!_repository.canBan(roomId: roomId, userId: userId)) {
      throw const RoomMembersPermissionDeniedException();
    }
    await _repository.unbanMember(roomId: roomId, userId: userId);
  }
}
