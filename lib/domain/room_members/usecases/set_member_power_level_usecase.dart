import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';

final class SetMemberPowerLevelUseCase {
  const SetMemberPowerLevelUseCase(this._repository);

  final RoomMembersRepository _repository;

  Future<void> execute({
    required String roomId,
    required String userId,
    required int powerLevel,
  }) => _repository.setPowerLevel(
    roomId: roomId,
    userId: userId,
    powerLevel: powerLevel,
  );
}
