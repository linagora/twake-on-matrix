import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/chat_backup/datasources/chat_backup_datasource.dart';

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
}
