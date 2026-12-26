import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/flutter_hive_collections_database.dart';

import '../../fake_client.dart';
import 'encrypted_hive_harness.dart';

class _ClearableDatabase extends MockDatabase {
  @override
  Future<void> clear() async {}

  @override
  Future<void> delete() async {}
}

final _legacyStore = hiveStores.last;

void _setMode(Directory folder, String mode) {
  if (Platform.isWindows) return;
  final result = Process.runSync('chmod', [mode, folder.path]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final disk = HiveDisk();
  late int openings;
  late Client client;

  setUp(() async {
    await disk.setUp();
    openings = 0;
    client = Client(
      'legacy',
      database: _ClearableDatabase(),
      legacyDatabaseBuilder: (client) {
        openings++;
        return FlutterHiveCollectionsDatabase.databaseBuilder(client);
      },
    );
    disk.storage.seedCipherKey();
    await _legacyStore.launch(storing: 'legacy-token');
    disk.expectEncrypted('legacy-token');
    disk.storage.readFailure = lockedKeystore();
  });
  tearDown(disk.tearDown);

  for (final (label, lock) in [
    ('the key', () {}),
    ('the key or the files', () => _setMode(disk.folder('box_client'), '000')),
  ]) {
    test(
      'a migration that cannot read $label keeps the account for a '
      'later launch, even when all is readable again at the clean-up',
      () async {
        final before = disk.bytes();
        final folder = disk.folder('box_client');
        addTearDown(() => _setMode(folder, '755'));
        lock();
        client.onLoginStateChanged.stream.listen(
          null,
          onError: (_) {
            disk.storage.readFailure = null;
            _setMode(folder, '755');
          },
        );

        await expectLater(client.init(), throwsA(anything));

        expect(openings, 2);
        expect(disk.storage.readFailure, isNull);
        expect(disk.bytes(), before);
        expect(disk.storage.deletes, isEmpty);
        expect(await _legacyStore.launchAndRead(), 'legacy-token');
      },
      skip: Platform.isWindows && label != 'the key',
    );
  }

  test('a session opened after a failed migration can log out while the key '
      'is still unreadable', () async {
    await expectLater(client.init(), throwsA(anything));
    client
      ..homeserver = Uri.parse('https://example.org')
      ..accessToken = 'token'
      ..setUserId('@me:example.org');

    await client.clear(reason: SessionClearReason.logout);

    expect(client.isLogged(), isFalse);
    expect(client.onLoginStateChanged.value, LoginState.loggedOut);
    expect(disk.storage.deletes, isEmpty);
  });
}
