import 'package:twake_chat/domain/group_info/entities/room_encryption.dart';
import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';

final class WatchRoomEncryptionUseCase {
  const WatchRoomEncryptionUseCase(this._repository);

  final GroupInfoRepository _repository;

  Stream<RoomEncryption> execute(String roomId) =>
      _repository.watchEncryption(roomId);
}
