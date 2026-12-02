import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';

final class BanMembersUseCase {
  const BanMembersUseCase(this._repository);

  final RoomMembersRepository _repository;

  Future<void> execute({
    required String roomId,
    required List<String> userIds,
  }) async {
    final allowed = userIds.every(
      (userId) => _repository.canBan(roomId: roomId, userId: userId),
    );
    if (!allowed) throw const RoomMembersPermissionDeniedException();
    await _repository.banMembers(roomId: roomId, userIds: userIds);
  }
}
