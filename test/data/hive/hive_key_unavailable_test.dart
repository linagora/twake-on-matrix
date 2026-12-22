import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/hive/hive_cipher.dart';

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
}
