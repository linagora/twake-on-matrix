import 'package:twake_chat/data/chat_backup/datasources/chat_backup_datasource.dart';
import 'package:twake_chat/domain/chat_backup/repositories/chat_backup_repository.dart';

final class ChatBackupRepositoryImpl implements ChatBackupRepository {
  const ChatBackupRepositoryImpl(this._datasource);

  final ChatBackupDatasource _datasource;

  @override
  Future<bool?> needsBackup() => _datasource.needsBackup();

  @override
  Future<bool> backUpRoomKeys() => _datasource.backUpRoomKeys();
}
