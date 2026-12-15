import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';

final class GetGroupInfoUseCase {
  const GetGroupInfoUseCase(this._repository);

  final GroupInfoRepository _repository;

  /// Reads the local copy of the room: nothing is sent to the server.
  ({bool isEncrypted, bool isSupportChat}) execute(String roomId) => (
    isEncrypted: _repository.isEncrypted(roomId),
    isSupportChat: _repository.supportChatRoomId() == roomId,
  );
}
