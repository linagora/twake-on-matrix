import 'dart:io';

import 'package:twake_chat/data/hive/hive_cipher.dart';
import 'package:twake_chat/migrate_steps/migrate_v6_to_v7/migrate_v6_to_v7.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/hive_collections_database.dart';
import 'package:flutter/foundation.dart' hide Key;
import 'package:hive/hive.dart';
import 'package:matrix/matrix.dart';
import 'package:path_provider/path_provider.dart';

class FlutterHiveCollectionsDatabase extends HiveCollectionsDatabase {
  FlutterHiveCollectionsDatabase(
    super.name,
    super.path, {
    super.key,
    super.onStartMigrating,
  });

  @override
  int get version => 8;

  static const String cipherStorageKey = hiveCipherStorageKey;

  static final _keyUnavailable = Expando<HiveKeyUnavailableException>();

  /// The SDK opens this database to migrate an account that is not logged in,
  /// and to clear it: at a logout, but also after a failed migration. That last
  /// one must not erase what the migration could not read, even if the key can
  /// be read again by then.
  static Future<HiveCipher?> _openCipher(
    Client client,
    String name,
    String path,
  ) async {
    final loggingOut = client.isLogged();
    if (loggingOut) _keyUnavailable[client] = null;
    if (_keyUnavailable[client] case final failure?) throw failure;
    try {
      return await openHiveCipher(name: name, path: path, erasing: loggingOut);
    } on HiveKeyUnavailableException catch (e) {
      _keyUnavailable[client] = e;
      rethrow;
    }
  }

  static Future<FlutterHiveCollectionsDatabase> databaseBuilder(
    Client client,
  ) async {
    Logs().d('Open Hive...');
    final name =
        'hive_collections_${client.clientName.replaceAll(' ', '_').toLowerCase()}';
    final path = await _findDatabasePath(client);
    final db = FlutterHiveCollectionsDatabase(
      name,
      path,
      key: await _openCipher(client, name, path),
      onStartMigrating: _onStartMigrating,
    );
    Logs().i('FlutterHiveCollectionsDatabase()::databaseBuilder()::open()');
    await db.open();
    Logs().d('Hive is ready');
    return db;
  }

  static Future<String> _findDatabasePath(Client client) async {
    Directory directory;
    try {
      if (Platform.isLinux) {
        directory = await getApplicationSupportDirectory();
      } else {
        directory = await getApplicationDocumentsDirectory();
      }
    } catch (_) {
      try {
        directory = await getLibraryDirectory();
      } catch (_) {
        directory = Directory.current;
      }
    }
    // do not destroy your stable FluffyChat in debug mode
    directory = Directory(
      directory.uri.resolve(kDebugMode ? 'hive_debug' : 'hive').toFilePath(),
    );
    directory.create(recursive: true);
    return directory.path;
  }

  @override
  int get maxFileSize => supportsFileStoring ? 100 * 1024 * 1024 : 0;

  @override
  bool get supportsFileStoring => true;

  static void _onStartMigrating(int currentVersion, int newVersion) async {
    Logs().d(
      'FlutterHiveCollectionsDatabase::startMigrationProcess() CurrentVersion - $currentVersion || NewVersion - $newVersion',
    );
    if (currentVersion == 6 && newVersion == 7) {
      await MigrateV6ToV7().onMigrate(currentVersion, newVersion);
    }
  }
}
