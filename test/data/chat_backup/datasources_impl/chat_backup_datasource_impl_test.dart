import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/chat_backup/datasources_impl/chat_backup_datasource_impl.dart';
import 'package:twake_chat/domain/chat_backup/entities/room_keys_backup_result.dart';

import '../fake_key_backup.dart';

class _FakeClient extends Fake implements Client {
  _FakeClient(this._backup);

  final FakeKeyBackup? _backup;

  @override
  Future<void>? get accountDataLoading => null;

  @override
  Encryption? get encryption => _backup?.encryption;

  @override
  DatabaseApi get database => _backup!.database;
}

void main() {
  Future<RoomKeysBackupResult> backUp(FakeKeyBackup? backup) =>
      ChatBackupDatasourceImpl(_FakeClient(backup)).backUpRoomKeys();

  test('nothing waits: nothing is uploaded', () async {
    final backup = FakeKeyBackup();

    expect(await backUp(backup), RoomKeysBackupResult.saved);
    expect(backup.uploads, 0);
  });

  test('uploads every waiting key, however many batches it takes', () async {
    final backup = FakeKeyBackup(waiting: 120);

    expect(await backUp(backup), RoomKeysBackupResult.saved);
    expect(backup.waiting, isEmpty);
    expect(backup.uploads, 3);
  });

  test('a key that still waits after its upload is a failure', () async {
    final backup = FakeKeyBackup(waiting: 1, accepts: false);

    expect(await backUp(backup), RoomKeysBackupResult.failed);
    expect(backup.uploads, 1);
  });

  test('a backup locked on this device is told apart from a failure', () async {
    final backup = FakeKeyBackup(waiting: 1, unlocked: false);

    expect(await backUp(backup), RoomKeysBackupResult.locked);
    expect(backup.waiting, isNotEmpty);
  });

  test('an account without a backup has nowhere to save its keys', () async {
    final backup = FakeKeyBackup(waiting: 1, enabled: false);

    expect(await backUp(backup), RoomKeysBackupResult.saved);
    expect(backup.uploads, 0);
  });

  test('no encryption: nothing to back up', () async {
    expect(await backUp(null), RoomKeysBackupResult.saved);
  });

  test('no client: nothing to back up', () async {
    expect(
      await const ChatBackupDatasourceImpl(null).backUpRoomKeys(),
      RoomKeysBackupResult.saved,
    );
  });
}
