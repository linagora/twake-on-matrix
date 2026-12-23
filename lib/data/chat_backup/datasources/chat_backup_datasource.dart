abstract class ChatBackupDatasource {
  /// `true` when the chat backup of the account is not set up, `false` when it
  /// is, `null` when it cannot be told (no client, encryption disabled).
  Future<bool?> needsBackup();

  Future<bool> backUpRoomKeys();
}
