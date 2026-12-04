import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';

final class TransferOwnershipUseCase {
  const TransferOwnershipUseCase(this._repository);

  final RoomMembersRepository _repository;

  Future<void> execute({required String roomId, required String userId}) =>
      _repository.transferOwnership(roomId: roomId, userId: userId);
}
