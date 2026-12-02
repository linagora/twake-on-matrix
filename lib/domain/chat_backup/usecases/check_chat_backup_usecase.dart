import 'package:twake_chat/domain/chat_backup/repositories/chat_backup_repository.dart';

final class CheckChatBackupUseCase {
  const CheckChatBackupUseCase(this._repository);

  final ChatBackupRepository _repository;

  /// See [ChatBackupRepository.needsBackup].
  Future<bool?> execute() => _repository.needsBackup();
}
