import 'dart:io';

import 'package:twake_chat/utils/platform_infos.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:twake_chat/data/hive/hive_cipher.dart';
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
    final files = await _files();
    final db = HiveCollectionToMDatabase(
      files.name,
      files.path,
      key: await openHiveCipher(files),
    );
    await db.open();
    Logs().d('Hive for ToM is ready');
    return db;
  }

  static Future<HiveCollectionFiles> _files() async =>
      HiveCollectionFiles('hive_collections_tom', await _findDatabasePath());

  /// Erases a database that cannot be opened.
  static Future<void> deleteFiles() async => (await _files()).delete();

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

  Future<void> open() async {
    _collection = await openDroppingUndecodableBox(
      '${name}_bad_keys',
      () => BoxCollection.open(
        name,
        {
          _tomConfigurationsBoxName,
          _federationConfigurationsBoxName,
          _thirdPartyContactsBox,
          _invitationStatusBox,
          _unifiedContactsBoxName,
        },
        path: path,
        key: key,
      ),
    );
    tomConfigurationsBox = await openDroppingUndecodableBox(
      '${name}_$_tomConfigurationsBoxName',
      () => _collection.openBox(_tomConfigurationsBoxName, preload: true),
      path: '$path$_tomConfigurationsBoxName',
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
