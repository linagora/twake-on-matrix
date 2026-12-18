// Sentry V2 SE Y7 XB WY T6: hive 2.2.3's BoxCollection.deleteFromDisk
// deletes nothing, so a database that cannot be read stays unreadable. The
// replacement must leave no file of the collection, for lazy and preloaded
// boxes alike.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:twake_chat/data/hive/hive_collection_files.dart';

void main() {
  late Directory root;
  late String path;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('hive_files_test');
    path = '${root.path}/hive';
  });

  tearDown(() async {
    await Hive.close();
    await root.delete(recursive: true);
  });

  Future<List<String>> filesLeft() async => [
    for (final entity in root.listSync(recursive: true))
      if (entity is File) entity.path,
  ];

  test('no file of the collection remains, with a preloaded and a lazy '
      'box', () async {
    const name = 'db';
    const boxes = {'preloaded', 'lazy'};
    final collection = await BoxCollection.open(name, boxes, path: path);
    final preloaded = await collection.openBox<Map>('preloaded', preload: true);
    final lazy = await collection.openBox<Map>('lazy');
    await preloaded.put('a', {'v': 1});
    await lazy.put('b', {'v': 2});
    await Hive.close();
    expect(await filesLeft(), isNotEmpty, reason: 'the boxes are on disk');

    await deleteHiveCollectionFiles(name, boxes, path);

    expect(await filesLeft(), isEmpty);
  });
}
