// Sentry V2 SE Y7 XB WY T6 ("Cannot read, unknown typeId"): a ToM database
// holding a frame Hive cannot decode must not fail at every launch. The
// builder starts an empty one instead.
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

  test('a database with an undecodable frame is replaced by an empty '
      'one', () async {
    // The preloaded box of the collection, at <path><box>/<name>_<box>.hive.
    final path = '${documents.path}/hive_debug';
    Hive.init(path);
    Hive.registerAdapter(_UnknownAdapter());
    final poisoned = await Hive.openBox<Object>(
      'hive_collections_tom_tom_configurations_box',
      collection: 'tom_configurations_box',
    );
    await poisoned.put('k', _Unknown());
    await Hive.close();
    Hive.resetAdapters();

    // Hive completes the failed open's completer with its error, which
    // nobody listens to: it surfaces as an uncaught zone error.
    final built = Completer<HiveCollectionToMDatabase>();
    runZonedGuarded(
      () => HiveCollectionToMDatabase.databaseBuilder().then(
        built.complete,
        onError: built.completeError,
      ),
      (_, _) {},
    );
    final db = await built.future;

    expect(await db.tomConfigurationsBox.getAllKeys(), isEmpty);
  });
}
