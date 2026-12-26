import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/hive/hive_collection_tom_database.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/flutter_hive_collections_database.dart';

import '../../fake_client.dart';

const cipherKeyName = FlutterHiveCollectionsDatabase.cipherStorageKey;

class FakeSecureStorage {
  final values = <String, String>{};
  final reads = <String>[];
  final deletes = <String>[];

  PlatformException? readFailure;

  PlatformException? decryptFailureUntilDeleted;

  String? get cipherKey => values[cipherKeyName];

  void seedCipherKey() =>
      values[cipherKeyName] = base64UrlEncode(Hive.generateSecureKey());

  Future<Object?> answer(MethodCall call) async {
    final arguments = call.arguments as Map;
    final key = arguments['key'] as String;
    return switch (call.method) {
      'read' => _read(key),
      'write' => values[key] = arguments['value'] as String,
      'delete' => _delete(key),
      _ => null,
    };
  }

  String? _read(String key) {
    reads.add(key);
    final failure = readFailure ?? decryptFailureUntilDeleted;
    if (failure != null) throw failure;
    return values[key];
  }

  String? _delete(String key) {
    deletes.add(key);
    values.remove(key);
    decryptFailureUntilDeleted = null;
    return null;
  }
}

class HiveStore<T> {
  const HiveStore(
    this.label, {
    required this.open,
    required this.write,
    required this.read,
  });

  final String label;
  final Future<T> Function() open;
  final Future<void> Function(T db, String value) write;
  final Future<Object?> Function(T db) read;

  Future<void> store(Object? db, String value) => write(db as T, value);

  Future<void> launch({String? storing}) async {
    final db = await open();
    if (storing != null) await write(db, storing);
    await Hive.close();
  }

  Future<Object?> launchAndRead() async {
    final db = await open();
    final value = await read(db);
    await Hive.close();
    return value;
  }
}

Future<FlutterHiveCollectionsDatabase> openLegacyDatabase([
  String clientName = 'legacy',
]) => FlutterHiveCollectionsDatabase.databaseBuilder(
  Client(clientName, database: MockDatabase()),
);

Future<void> storeLegacyAccount(
  FlutterHiveCollectionsDatabase db,
  String token,
) => db.insertClient(
  'legacy',
  'https://example.org',
  token,
  null,
  null,
  '@me:example.org',
  'DEVICE',
  'Phone',
  null,
  null,
  null,
);

final hiveStores = <HiveStore<Object?>>[
  HiveStore<HiveCollectionToMDatabase>(
    'ToM configurations',
    open: HiveCollectionToMDatabase.databaseBuilder,
    write: (db, value) => db.tomConfigurationsBox.put('k', {'value': value}),
    read: (db) async => (await db.tomConfigurationsBox.get('k'))?['value'],
  ),
  HiveStore<HiveCollectionToMDatabase>(
    'contact invitations',
    open: HiveCollectionToMDatabase.databaseBuilder,
    write: (db, value) => db.invitationStatus.put('k', {'value': value}),
    read: (db) async => (await db.invitationStatus.get('k'))?['value'],
  ),
  HiveStore<FlutterHiveCollectionsDatabase>(
    'legacy account',
    open: () => openLegacyDatabase(),
    write: storeLegacyAccount,
    read: (db) async => (await db.getClient('legacy'))?['token'],
  ),
];

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');
const _secureStorage = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

class HiveDisk {
  late Directory _documents;
  late FakeSecureStorage storage;

  Future<void> setUp() async {
    _documents = await Directory.systemTemp.createTemp('hive_key_test');
    storage = FakeSecureStorage();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(_pathProvider, (_) async => _documents.path)
      ..setMockMethodCallHandler(
        _secureStorage,
        (call) => storage.answer(call),
      );
    Hive.init('${_documents.path}/hive_debug');
  }

  Future<void> tearDown() async {
    await Hive.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(_pathProvider, null)
      ..setMockMethodCallHandler(_secureStorage, null);
    await _documents.delete(recursive: true);
  }

  Future<void> storeThenLock() async {
    storage.seedCipherKey();
    for (final store in hiveStores) {
      await store.launch(storing: 'left-secret');
    }
    expectEncrypted('left-secret');
    expect(dataOf('hive_collections_tom'), hasLength(2));
    expect(dataOf('hive_collections_legacy'), isNotEmpty);
    storage.readFailure = lockedKeystore();
  }

  Map<String, List<int>> dataOf(String collection) => {
    for (final MapEntry(key: path, value: content) in bytes().entries)
      if (content.isNotEmpty && path.contains('/${collection}_')) path: content,
  };

  Directory folder(String box) =>
      Directory('${_documents.path}/hive_debug$box');

  Map<String, List<int>> bytes() => {
    for (final file
        in _documents.listSync(recursive: true).whereType<File>().toList())
      file.path: file.readAsBytesSync(),
  };

  bool holdsClearText(String value) =>
      bytes().values.any((content) => latin1.decode(content).contains(value));

  void expectEncrypted(String value) {
    expect(bytes().values.any((content) => content.isNotEmpty), isTrue);
    expect(holdsClearText(value), isFalse);
  }
}

PlatformException lockedKeystore() => PlatformException(
  code: 'Exception encountered',
  message: 'read',
  details: 'android.security.KeyStoreException: Keystore is locked',
);
