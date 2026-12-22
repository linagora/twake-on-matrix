import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:twake_chat/data/hive/hive_collection_tom_database.dart';

class _Unknown {}

class _UnknownAdapter extends TypeAdapter<_Unknown> {
  @override
  final int typeId = 104;

  @override
  _Unknown read(BinaryReader reader) => _Unknown();

  @override
  void write(BinaryWriter writer, _Unknown obj) {}
}

Future<HiveCollectionToMDatabase> _build() {
  final built = Completer<HiveCollectionToMDatabase>();
  runZonedGuarded(
    () => HiveCollectionToMDatabase.databaseBuilder().then(
      built.complete,
      onError: built.completeError,
    ),
    (_, _) {},
  );
  return built.future;
}

const _undecodable = {
  'the configurations box': (
    name: 'hive_collections_tom_tom_configurations_box',
    collection: 'tom_configurations_box',
  ),
  'the long keys box': (
    name: 'hive_collections_tom_bad_keys',
    collection: null,
  ),
};

List<CollectionBox<Map>> _otherBoxes(HiveCollectionToMDatabase db) => [
  db.federationConfigurationsBox,
  db.thirdPartyContactsBox,
  db.invitationStatus,
  db.unifiedContactsBox,
];

Future<void> _poison(({String name, String? collection}) box) async {
  Hive.registerAdapter(_UnknownAdapter());
  final poisoned = await Hive.openBox<Object>(
    box.name,
    collection: box.collection,
  );
  await poisoned.put('k', _Unknown());
  await Hive.close();
  Hive.resetAdapters();
}

void _undecodableBoxes(String Function() path) {
  _undecodable.forEach((label, box) {
    test('only $label is dropped when it is undecodable', () async {
      Hive.init(path());
      final first = await _build();
      for (final other in _otherBoxes(first)) {
        await other.put('contact', {'id': 'kept'});
      }
      await Hive.close();
      await _poison(box);

      final again = await _build();

      expect(await again.tomConfigurationsBox.getAllKeys(), isEmpty);
      for (final other in _otherBoxes(again)) {
        expect(await other.get('contact'), {'id': 'kept'});
      }
    });
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory documents;

  setUp(() async {
    documents = await Directory.systemTemp.createTemp('tom_hive_test');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => documents.path,
    );
  });

  tearDown(() async {
    await Hive.close();
    await documents.delete(recursive: true);
  });

  _undecodableBoxes(() => '${documents.path}/hive_debug');

  test('stored data survives a restart', () async {
    Hive.init('${documents.path}/hive_debug');
    final first = await _build();
    await first.invitationStatus.put('contact', {'invitationId': 'i1'});
    await Hive.close();

    final again = await _build();

    expect(await again.invitationStatus.get('contact'), {'invitationId': 'i1'});
  });

  test('a file system error is rethrown and keeps the stored data', () async {
    final path = '${documents.path}/hive_debug';
    Hive.init(path);
    final first = await _build();
    await first.invitationStatus.put('contact', {'invitationId': 'i1'});
    await Hive.close();

    final file = File(
      '${path}tom_configurations_box/'
      'hive_collections_tom_tom_configurations_box.hive',
    );
    final aside = await file.rename('${file.path}.aside');
    final blocker = await Directory(file.path).create();

    await expectLater(_build(), throwsA(isA<FileSystemException>()));

    await Hive.close();
    await blocker.delete();
    await aside.rename(file.path);
    final again = await _build();
    expect(await again.invitationStatus.get('contact'), {'invitationId': 'i1'});
  });
}
