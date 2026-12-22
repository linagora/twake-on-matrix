import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/hive/hive_cipher.dart';
import 'package:twake_chat/data/hive/hive_collection_tom_database.dart';

import 'encrypted_hive_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final disk = HiveDisk();

  setUp(disk.setUp);
  tearDown(disk.tearDown);

  for (final store in hiveStores) {
    test('a key that cannot be read stops the launch and keeps the encrypted '
        '${store.label} for the next one', () async {
      disk.storage.seedCipherKey();
      final key = disk.storage.cipherKey;
      await store.launch(storing: 'kept-secret');
      disk.expectEncrypted('kept-secret');
      final before = disk.bytes();

      disk.storage.readFailure = lockedKeystore();
      await expectLater(
        store.launch(),
        throwsA(isA<HiveKeyUnavailableException>()),
      );

      expect(disk.bytes(), before);
      expect(disk.storage.deletes, isEmpty);
      expect(disk.storage.cipherKey, key);

      disk.storage.readFailure = null;
      expect(await store.launchAndRead(), 'kept-secret');
    });
  }

  test('once its files are deleted, the ToM database opens while the key is '
      'still unreadable, and the legacy account is untouched', () async {
    await disk.storeThenLock();
    final legacy = disk.dataOf('hive_collections_legacy');

    await HiveCollectionToMDatabase.deleteFiles();

    expect(disk.dataOf('hive_collections_tom'), isEmpty);
    for (final store in hiveStores.take(2)) {
      expect(await store.launchAndRead(), isNull);
      await store.launch(storing: 'new-value');
      expect(await store.launchAndRead(), 'new-value');
    }
    expect(disk.dataOf('hive_collections_legacy'), legacy);
    expect(disk.storage.deletes, isEmpty);
  });
}
