import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';

final class RemoveMembersUseCase {
  const RemoveMembersUseCase(this._repository);

  final RoomMembersRepository _repository;

  Future<void> execute({
    required String roomId,
    required List<String> userIds,
  }) => _repository.removeMembers(roomId: roomId, userIds: userIds);
}
