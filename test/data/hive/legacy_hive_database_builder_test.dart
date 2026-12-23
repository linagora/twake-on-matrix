import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/flutter_hive_collections_database.dart';

import '../../fake_client.dart';

class _Unknown {}

class _UnknownAdapter extends TypeAdapter<_Unknown> {
  @override
  final int typeId = 104;

  @override
  _Unknown read(BinaryReader reader) => _Unknown();

  @override
  void write(BinaryWriter writer, _Unknown obj) {}
}

const _name = 'hive_collections_legacy';
const _room = '!r:example.org';

Future<FlutterHiveCollectionsDatabase> _build() {
  final built = Completer<FlutterHiveCollectionsDatabase>();
  runZonedGuarded(
    () => FlutterHiveCollectionsDatabase.databaseBuilder(
      Client('legacy', database: MockDatabase()),
    ).then(built.complete, onError: built.completeError),
    (_, _) {},
  );
  return built.future;
}

Future<void> _storeAccount(FlutterHiveCollectionsDatabase db) async {
  await db.insertClient(
    'legacy',
    'https://example.org',
    'token',
    null,
    null,
    '@me:example.org',
    'DEVICE',
    'Phone',
    null,
    null,
    null,
  );
  await db.storeInboundGroupSession(
    _room,
    'session',
    'pickle',
    '{}',
    '{}',
    '{}',
    'sender',
    '{}',
  );
}

Future<void> _expectAccountKept(FlutterHiveCollectionsDatabase db) async {
  expect((await db.getClient('legacy'))?['token'], 'token');
  expect((await db.getInboundGroupSession(_room, 'session'))?.pickle, 'pickle');
}

File _roomsFile(String path) =>
    File('${path}box_rooms/${_name}_box_rooms.hive');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory documents;
  late String path;

  setUp(() async {
    documents = await Directory.systemTemp.createTemp('legacy_hive_test');
    path = '${documents.path}/hive_debug';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => documents.path,
        );
    Hive.init(path);
    await _storeAccount(await _build());
    await Hive.close();
  });

  tearDown(() async {
    await Hive.close();
    await documents.delete(recursive: true);
  });

  test('the account and its keys survive a restart', () async {
    await _expectAccountKept(await _build());
  });

  test('a file system error is rethrown and keeps the account and its '
      'keys', () async {
    final file = _roomsFile(path);
    final aside = await file.rename('${file.path}.aside');
    final blocker = await Directory(file.path).create();

    await expectLater(_build(), throwsA(isA<FileSystemException>()));

    await Hive.close();
    await blocker.delete();
    await aside.rename(file.path);
    await _expectAccountKept(await _build());
  });

  test('an undecodable box is recovered and the readable boxes are '
      'kept', () async {
    Hive.registerAdapter(_UnknownAdapter());
    final poisoned = await Hive.openBox<Object>(
      '${_name}_box_rooms',
      collection: 'box_rooms',
    );
    await poisoned.put('k', _Unknown());
    await Hive.close();
    Hive.resetAdapters();

    await _expectAccountKept(await _build());
  });
}
