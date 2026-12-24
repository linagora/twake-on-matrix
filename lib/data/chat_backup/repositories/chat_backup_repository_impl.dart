import 'package:twake_chat/domain/chat_backup/entities/room_keys_backup_result.dart';
import 'package:twake_chat/data/chat_backup/datasources/chat_backup_datasource.dart';
import 'package:twake_chat/domain/chat_backup/repositories/chat_backup_repository.dart';

final class ChatBackupRepositoryImpl implements ChatBackupRepository {
  const ChatBackupRepositoryImpl(this._datasource);

  final ChatBackupDatasource _datasource;

  @override
  Future<bool?> needsBackup() => _datasource.needsBackup();

  @override
  Future<RoomKeysBackupResult> backUpRoomKeys() => _datasource.backUpRoomKeys();
}
