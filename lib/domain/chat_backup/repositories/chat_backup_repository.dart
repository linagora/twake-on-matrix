import 'package:twake_chat/domain/chat_backup/entities/room_keys_backup_result.dart';

abstract class ChatBackupRepository {
  /// `true` when the chat backup of the account is not set up, `false` when it
  /// is, `null` when it cannot be told (no client, encryption disabled).
  Future<bool?> needsBackup();

  Future<RoomKeysBackupResult> backUpRoomKeys();
}
