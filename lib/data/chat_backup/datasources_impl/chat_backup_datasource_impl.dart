import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/chat_backup/datasources/chat_backup_datasource.dart';
import 'package:twake_chat/domain/chat_backup/entities/room_keys_backup_result.dart';

final class ChatBackupDatasourceImpl implements ChatBackupDatasource {
  const ChatBackupDatasourceImpl(this._client);

  final Client? _client;

  @override
  Future<bool?> needsBackup() async {
    final client = _client;
    if (client == null || !client.encryptionEnabled) return null;
    await client.accountDataLoading;
    await client.userDeviceKeysLoading;
    if (client.prevBatch == null) {
      await client.onSync.stream.first;
    }
    final crossSigning =
        await client.encryption?.crossSigning.isCached() ?? false;
    Logs().d("ChatBackupDatasource - crossSigning: $crossSigning");
    final needsBootstrap =
        await client.encryption?.keyManager.isCached() == false ||
        client.encryption?.crossSigning.enabled == false ||
        crossSigning == false;
    Logs().d("ChatBackupDatasource - needsBootstrap: $needsBootstrap");
    final isUnknownSession = client.isUnknownSession;
    Logs().d("ChatBackupDatasource - isUnknownSession: $isUnknownSession");
    return needsBootstrap || isUnknownSession;
  }

  @override
  Future<RoomKeysBackupResult> backUpRoomKeys() async {
    final client = _client;
    final keyManager = client?.encryption?.keyManager;
    if (client == null || keyManager == null) return RoomKeysBackupResult.saved;
    await client.accountDataLoading;
    if (!keyManager.enabled) return RoomKeysBackupResult.saved;
    var waiting = await _waitingSessionIds(client);
    while (waiting.isNotEmpty) {
      await keyManager.uploadInboundGroupSessions();
      final left = await _waitingSessionIds(client);
      if (left.any(waiting.contains)) {
        return await keyManager.isCached()
            ? RoomKeysBackupResult.failed
            : RoomKeysBackupResult.locked;
      }
      waiting = left;
    }
    return RoomKeysBackupResult.saved;
  }

  Future<Set<String>> _waitingSessionIds(Client client) async {
    final sessions = await client.database.getInboundGroupSessionsToUpload();
    return {for (final session in sessions) session.sessionId};
  }
}
