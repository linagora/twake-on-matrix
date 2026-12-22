import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:twake_chat/data/hive/hive_collection_tom_database.dart';
import 'package:twake_chat/utils/platform_infos.dart';

import 'encrypted_hive_harness.dart';

final _badPadding = PlatformException(
  code: 'Exception encountered',
  message: 'javax.crypto.BadPaddingException: BAD_DECRYPT',
);

final _lostKeys = <String, void Function(FakeSecureStorage)>{
  'BadPaddingException in the message': (storage) =>
      storage.decryptFailureUntilDeleted = _badPadding,
  'AEADBadTagException in the details': (storage) =>
      storage.decryptFailureUntilDeleted = PlatformException(
        code: 'Exception encountered',
        message: 'read',
        details: 'javax.crypto.AEADBadTagException\n\tat android.security',
      ),
  'a stored key that is not base64': (storage) =>
      storage.values[cipherKeyName] = '%not base64%',
  'a stored key of the wrong length': (storage) =>
      storage.values[cipherKeyName] = base64UrlEncode([1, 2, 3]),
};

void _nothingEncryptedToLose(HiveDisk disk, HiveStore<Object?> store) {
  test('without any file, a key that cannot be read still opens the '
      '${store.label}, and what is stored survives the same failure', () async {
    disk.storage
      ..seedCipherKey()
      ..readFailure = lockedKeystore();

    await store.launch(storing: 'plain-value');
    expect(disk.holdsClearText('plain-value'), isTrue);

    expect(await store.launchAndRead(), 'plain-value');
    expect(disk.storage.deletes, isEmpty);
  });

  test('with encrypted ${store.label} files that hold no data, a key that '
      'cannot be read still opens them', () async {
    disk.storage.seedCipherKey();
    await store.launch();
    disk.storage.readFailure = lockedKeystore();

    await store.launch(storing: 'plain-value');

    expect(await store.launchAndRead(), 'plain-value');
    expect(disk.storage.deletes, isEmpty);
  });
}

void _lostKey(HiveDisk disk, HiveStore<Object?> store) {
  _lostKeys.forEach((label, loseKey) {
    test('$label replaces the key and the ${store.label} keep new data across '
        'restarts', () async {
      disk.storage.seedCipherKey();
      final lostKey = disk.storage.cipherKey;
      await store.launch(storing: 'lost-secret');
      disk.expectEncrypted('lost-secret');
      loseKey(disk.storage);

      await store.launch(storing: 'new-secret');

      expect(disk.storage.deletes, [cipherKeyName]);
      expect(
        disk.storage.cipherKey,
        Platform.isLinux ? isNull : allOf(isNotNull, isNot(lostKey)),
      );
      expect(disk.holdsClearText('new-secret'), Platform.isLinux);
      expect(await store.launchAndRead(), 'new-secret');
      expect(await store.launchAndRead(), 'new-secret');
    });
  });
}

void _unchanged(HiveDisk disk, HiveStore<Object?> store) {
  test('without a stored key, one is created and the ${store.label} survive '
      'a restart', () async {
    await store.launch(storing: 'secret');

    expect(disk.storage.cipherKey, Platform.isLinux ? isNull : isNotNull);
    expect(disk.holdsClearText('secret'), Platform.isLinux);
    expect(await store.launchAndRead(), 'secret');
  });

  test('on iOS the ${store.label} never read the secure storage', () async {
    PlatformInfos.isTestingForIOS = true;
    addTearDown(() => PlatformInfos.isTestingForIOS = false);

    await store.launch(storing: 'plain-value');

    expect(await store.launchAndRead(), 'plain-value');
    expect(disk.storage.reads, isEmpty);
  });
}

void _emptiedToMDatabase(HiveDisk disk) {
  test('a key that cannot be read still opens a ToM database emptied by a '
      'logout', () async {
    disk.storage.seedCipherKey();
    final db = await HiveCollectionToMDatabase.databaseBuilder();
    await db.tomConfigurationsBox.put('k', {'value': 'erased-secret'});
    await db.thirdPartyContactsBox.put('k', {'value': 'erased-secret'});
    await db.clear();
    await Hive.close();
    disk.expectEncrypted('erased-secret');
    disk.storage.readFailure = lockedKeystore();

    final reopened = await HiveCollectionToMDatabase.databaseBuilder();

    expect(await reopened.tomConfigurationsBox.getAllKeys(), isEmpty);
    expect(await reopened.thirdPartyContactsBox.getAllKeys(), isEmpty);
    expect(disk.storage.deletes, isEmpty);
  });
}

void _openedTogether(HiveDisk disk) {
  test('two databases opened together replace a lost key once and both keep '
      'their new data', () async {
    final together = [hiveStores.first, hiveStores.last];
    disk.storage
      ..seedCipherKey()
      ..decryptFailureUntilDeleted = _badPadding;

    final opened = await Future.wait(together.map((store) => store.open()));
    for (final (i, store) in together.indexed) {
      await store.store(opened[i], 'secret-$i');
    }
    await Hive.close();

    expect(disk.storage.deletes, [cipherKeyName]);
    expect(await together.first.launchAndRead(), 'secret-0');
    expect(await together.last.launchAndRead(), 'secret-1');
  });
}

void _neighbourAccount(HiveDisk disk) {
  test('the encrypted data of the account a_b neither stops the account a '
      'from opening nor is touched by it', () async {
    disk.storage.seedCipherKey();
    final neighbour = await openLegacyDatabase('a_b');
    await storeLegacyAccount(neighbour, 'neighbour-token');
    await neighbour.storeOlmSession('identity', 'session', 'pickle', 0);
    await Hive.close();
    disk.expectEncrypted('neighbour-token');
    final before = disk.bytes();
    disk.storage.readFailure = lockedKeystore();

    final own = await openLegacyDatabase('a');

    expect(await own.getClient('a'), isNull);
    await Hive.close();
    final after = disk.bytes();
    expect({for (final path in before.keys) path: after[path]}, before);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final disk = HiveDisk();

  setUp(disk.setUp);
  tearDown(disk.tearDown);

  for (final store in hiveStores) {
    _nothingEncryptedToLose(disk, store);
    _lostKey(disk, store);
    _unchanged(disk, store);
  }

  _emptiedToMDatabase(disk);
  _openedTogether(disk);
  _neighbourAccount(disk);

  test('a key that cannot be read still opens the legacy database of a '
      'migrated account', () async {
    disk.storage.seedCipherKey();
    final legacy = await openLegacyDatabase();
    await storeLegacyAccount(legacy, 'migrated-token');
    await legacy.storeInboundGroupSession(
      '!r:example.org',
      'session',
      'pickle',
      '{}',
      '{}',
      '{}',
      'sender',
      '{}',
    );
    await legacy.clear();
    await legacy.delete();
    await Hive.close();
    await (await openLegacyDatabase()).close();
    await Hive.close();
    disk.expectEncrypted('migrated-token');
    disk.storage.readFailure = lockedKeystore();

    final reopened = await openLegacyDatabase();

    expect(await reopened.getClient('legacy'), isNull);
    expect(disk.storage.deletes, isEmpty);
  });
}
