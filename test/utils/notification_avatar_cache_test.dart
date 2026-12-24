import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/notification_avatar_cache.dart';

void main() {
  late Directory root;
  late Directory folder;
  late NotificationAvatarCache cache;
  var downloads = 0;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('notiavatars');
    folder = Directory('${root.path}/notiavatars');
    cache = NotificationAvatarCache(folder, maxFiles: 3);
    downloads = 0;
  });

  tearDown(() => root.delete(recursive: true));

  Future<File?> get(String room, {List<int>? bytes = const [1, 2, 3]}) =>
      cache.get(Uri.parse('mxc://example.com/$room'), () async {
        downloads++;
        return bytes;
      });

  List<String> stored() => folder.existsSync()
      ? [for (final entry in folder.listSync()) entry.path]
      : [];

  test('an avatar already on disk is not downloaded again', () async {
    final first = await get('a');
    final second = await get('a');

    expect(downloads, 1);
    expect(second!.path, first!.path);
    expect(await second.readAsBytes(), [1, 2, 3]);
  });

  test('a failed download leaves no file', () async {
    expect(await get('a', bytes: null), isNull);
    expect(stored(), isEmpty);
  });

  test('a write leaves only the avatar behind', () async {
    final file = await get('a');

    expect(stored(), [file!.path]);
  });

  test('concurrent writes of one room never expose a partial file', () async {
    const length = 8 * 1024 * 1024;
    final file = File(
      '${folder.path}/${Uri.encodeComponent('mxc://example.com/a')}',
    );
    var writing = true;
    final seen = <int>{};
    Future<void> watch() async {
      while (writing) {
        if (await file.exists()) seen.add(await file.length());
        await Future<void>.delayed(Duration.zero);
      }
    }

    final watcher = watch();
    final written = await Future.wait([
      get('a', bytes: List.filled(length, 1)),
      get('a', bytes: List.filled(length, 2)),
    ]);
    writing = false;
    await watcher;

    expect(seen.difference({length}), isEmpty);
    for (final result in written) {
      final bytes = await result!.readAsBytes();
      expect(bytes.length, length);
      expect(bytes.toSet(), hasLength(1));
    }
    expect(stored(), [written.first!.path]);
  });

  test('over the limit the oldest avatar goes and the new one stays', () async {
    final kept = <String>[];
    for (final (index, room) in ['a', 'b', 'c'].indexed) {
      final file = await get(room);
      await file!.setLastModified(DateTime(2020, 1, 3 - index));
      kept.add(file.path);
    }

    final newest = await get('d');

    expect(stored(), unorderedEquals([kept[0], kept[1], newest!.path]));
  });

  test('clearing removes every avatar', () async {
    await get('a');
    await get('b');

    await cache.clear();
    expect(stored(), isEmpty);

    await get('a');
    expect(downloads, 3);
  });

  test('clearing before any notification is not an error', () async {
    await expectLater(cache.clear(), completes);
  });
}
