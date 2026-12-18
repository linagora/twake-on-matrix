import 'package:twake_chat/utils/secure_storage.dart';
import 'dart:convert';
import 'dart:io';

import 'package:twake_chat/utils/matrix_sdk_extensions/flutter_hive_collections_database.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:twake_chat/data/hive/hive_collection_files.dart';
import 'package:matrix/matrix.dart';
import 'package:path_provider/path_provider.dart';

class HiveCollectionToMDatabase {
  final String name;
  final String path;
  final HiveCipher? key;

  late BoxCollection _collection;

  String get _tomConfigurationsBoxName => 'tom_configurations_box';

  String get _federationConfigurationsBoxName =>
      'federation_configurations_box';

  String get _thirdPartyContactsBox => 'third_party_contacts_box';

  String get _invitationStatusBox => 'invitation_status_box';

  String get _unifiedContactsBoxName => 'unified_contacts_box';

  late CollectionBox<Map> tomConfigurationsBox;

  late CollectionBox<Map> federationConfigurationsBox;

  late CollectionBox<Map> thirdPartyContactsBox;

  late CollectionBox<Map> invitationStatus;

  /// Local read model for contacts, keyed by `userId|matrixId` (multi-account
  /// scoped, same convention as [thirdPartyContactsBox]).
  late CollectionBox<Map> unifiedContactsBox;

  HiveCollectionToMDatabase(this.name, this.path, {this.key});

  static Future<HiveCollectionToMDatabase> databaseBuilder() async {
    Logs().d('Open Hive for ToM...');
    HiveAesCipher? hiverCipher;
    try {
      if (PlatformInfos.isIOS) {
        // ignore: unawaited_futures
        throw MissingPluginException();
      }

      final containsEncryptionKey =
          await secureStorage.read(
            key: FlutterHiveCollectionsDatabase.cipherStorageKey,
          ) !=
          null;
      if (!containsEncryptionKey) {
        // do not try to create a buggy secure storage for new Linux users
        if (Platform.isLinux) throw MissingPluginException();
        final key = Hive.generateSecureKey();
        await secureStorage.write(
          key: FlutterHiveCollectionsDatabase.cipherStorageKey,
          value: base64UrlEncode(key),
        );
      }

      // workaround for if we just wrote to the key and it still doesn't exist
      final rawEncryptionKey = await secureStorage.read(
        key: FlutterHiveCollectionsDatabase.cipherStorageKey,
      );
      if (rawEncryptionKey == null) throw MissingPluginException();

      hiverCipher = HiveAesCipher(base64Url.decode(rawEncryptionKey));
    } on MissingPluginException catch (_) {
      secureStorage
          .delete(key: FlutterHiveCollectionsDatabase.cipherStorageKey)
          .catchError((_) {});
      Logs().i('Hive encryption is not supported on this platform');
    } catch (e, s) {
      secureStorage
          .delete(key: FlutterHiveCollectionsDatabase.cipherStorageKey)
          .catchError((_) {});
      Logs().w('Unable to init Hive encryption', e, s);
    }

    final db = HiveCollectionToMDatabase(
      'hive_collections_tom',
      await _findDatabasePath(),
      key: hiverCipher,
    );
    try {
      await db.open();
    } catch (e, s) {
      // A cache of the ToM server: start an empty one rather than fail on the
      // same unreadable file at every launch.
      Logs().w(
        'Unable to open ToM Hive. Delete its files and reopen it.',
        e,
        s,
      );
      await db.deleteFiles();
      await db.open();
    }
    Logs().d('Hive for ToM is ready');
    return db;
  }

  static Future<String> _findDatabasePath() async {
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

  Set<String> get _boxNames => {
    _tomConfigurationsBoxName,
    _federationConfigurationsBoxName,
    _thirdPartyContactsBox,
    _invitationStatusBox,
    _unifiedContactsBoxName,
  };

  /// Deletes the files of this database, also when it cannot be opened.
  Future<void> deleteFiles() =>
      deleteHiveCollectionFiles(name, _boxNames, path);

  Future<void> open() async {
    _collection = await BoxCollection.open(
      name,
      _boxNames,
      path: path,
      key: key,
    );
    tomConfigurationsBox = await _collection.openBox(
      _tomConfigurationsBoxName,
      preload: true,
    );
    federationConfigurationsBox = await _collection.openBox(
      _federationConfigurationsBoxName,
    );
    thirdPartyContactsBox = await _collection.openBox(_thirdPartyContactsBox);
    invitationStatus = await _collection.openBox(_invitationStatusBox);
    unifiedContactsBox = await _collection.openBox(_unifiedContactsBoxName);
  }

  Future<void> clear() async {
    await tomConfigurationsBox.clear();
    await federationConfigurationsBox.clear();
    await thirdPartyContactsBox.clear();
    await unifiedContactsBox.clear();
    if (PlatformInfos.isMobile) {
      await _collection.deleteFromDisk();
    }
  }
}
