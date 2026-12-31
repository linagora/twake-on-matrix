import 'package:twake_chat/domain/chat_backup/entities/room_keys_backup_result.dart';
import 'package:twake_chat/domain/chat_backup/repositories/chat_backup_repository.dart';

final class BackUpRoomKeysUseCase {
  const BackUpRoomKeysUseCase(this._repository);

  final ChatBackupRepository _repository;

  Future<RoomKeysBackupResult> execute() => _repository.backUpRoomKeys();
}
