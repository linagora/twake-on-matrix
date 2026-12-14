import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/presentation/extensions/shared_media_file_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';

/// Need (PR #4081, threads on receive_sharing_intent_mixin.dart):
/// - Android ACTION_SEND with EXTRA_STREAM + EXTRA_TEXT makes the plugin
///   (89cfef3, ReceiveSharingIntentPlugin.toJsonObjects) emit TWO entries, the
///   file then the text (type text, mime text/plain). The file is shared; the
///   text is never opened as a file path and does not make the share fail.
/// - One readable and one unreadable entry: the readable one is shared AND the
///   user is told one file could not be opened (unreadableCount). All
///   unreadable: nothing to share, same count, so the caller shows a message
///   and no share page.
///
/// Seam (to be written by the code author):
///   class SharedFilesBatch { final List<MatrixFile> files; final int unreadableCount; }
///   Future<SharedFilesBatch> readSharedFiles(List<SharedMediaFile> entries)
/// in lib/presentation/extensions/shared_media_file_extension.dart. The mixin
/// calls it, shows the notice when unreadableCount > 0, opens the share page
/// only when files is not empty.
void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('shared_files'));
  tearDown(() => dir.deleteSync(recursive: true));

  SharedMediaFile readable(String name) {
    final file = File('${dir.path}/$name')..writeAsStringSync('content $name');
    return SharedMediaFile(
      path: file.path,
      type: SharedMediaType.file,
      mimeType: 'application/pdf',
    );
  }

  SharedMediaFile unreadable(String name) => SharedMediaFile(
    path: 'content://provider/$name',
    type: SharedMediaType.unreadable,
  );

  SharedMediaFile text(String body) => SharedMediaFile(
    path: body,
    type: SharedMediaType.text,
    mimeType: 'text/plain',
  );

  test('a file shared with a caption is shared, the caption is not read as '
      'a path and does not fail the share', () async {
    final batch = await readSharedFiles([readable('a.pdf'), text('caption')]);

    expect(batch.files.map((f) => f.name), ['a.pdf']);
    expect(batch.unreadableCount, 0);
  });

  test('a caption never counts as an unreadable file', () async {
    final batch = await readSharedFiles([
      readable('a.pdf'),
      text('/etc/hosts'),
    ]);

    expect(batch.files, hasLength(1));
    expect(batch.unreadableCount, 0);
  });

  test('a readable and an unreadable file: the readable one is shared and '
      'one file is reported as not opened', () async {
    final batch = await readSharedFiles([
      readable('a.pdf'),
      unreadable('b.pdf'),
    ]);

    expect(batch.files.map((f) => f.name), ['a.pdf']);
    expect(batch.unreadableCount, 1);
  });

  test('only unreadable files: nothing to share, all reported', () async {
    final batch = await readSharedFiles([
      unreadable('a.pdf'),
      unreadable('b.pdf'),
    ]);

    expect(batch.files, isEmpty);
    expect(batch.unreadableCount, 2);
  });

  test('only readable files: all shared, nothing reported', () async {
    final batch = await readSharedFiles([readable('a.pdf'), readable('b.pdf')]);

    expect(batch.files.map((f) => f.name), ['a.pdf', 'b.pdf']);
    expect(batch.unreadableCount, 0);
  });
  test('the text shared next to the files is returned', () async {
    final batch = await readSharedFiles([readable('a.pdf'), text('caption')]);

    expect(batch.text, 'caption');
  });

  test('a link shared next to the files is returned as the text', () async {
    final batch = await readSharedFiles([
      unreadable('preview.jpg'),
      SharedMediaFile(path: 'https://twake.app', type: SharedMediaType.url),
    ]);

    expect(batch.text, 'https://twake.app');
  });

  test('no text shared: the text is null', () async {
    final batch = await readSharedFiles([readable('a.pdf')]);

    expect(batch.text, isNull);
  });

  SharedMediaFile missing(String name) =>
      SharedMediaFile(path: '${dir.path}/$name', type: SharedMediaType.file);

  test('a file that cannot be read does not lose the others: it is shared '
      'without it and counted as not opened', () async {
    final batch = await readSharedFiles([
      readable('a.pdf'),
      missing('gone.pdf'),
      readable('c.pdf'),
    ]);

    expect(batch.files.map((f) => f.name), ['a.pdf', 'c.pdf']);
    expect(batch.unreadableCount, 1);
  });

  test(
    'a file that fails to read adds to the entries typed unreadable',
    () async {
      final batch = await readSharedFiles([
        readable('a.pdf'),
        unreadable('b.pdf'),
        missing('gone.pdf'),
      ]);

      expect(batch.files.map((f) => f.name), ['a.pdf']);
      expect(batch.unreadableCount, 2);
    },
  );

  test(
    'every file failing: nothing to share, all counted, caption kept',
    () async {
      final batch = await readSharedFiles([
        missing('a.pdf'),
        missing('b.pdf'),
        text('caption'),
      ]);

      expect(batch.files, isEmpty);
      expect(batch.unreadableCount, 2);
      expect(batch.text, 'caption');
    },
  );

  test('on iOS the file is never deleted, even in a folder named like the '
      'Android cache folder of the plugin', () async {
    PlatformInfos.isTestingForIOS = true;
    addTearDown(() => PlatformInfos.isTestingForIOS = false);
    final folder = Directory(
      '${dir.path}/${ReceiveSharingIntent.androidSharedFilesFolder}',
    )..createSync();
    final file = File('${folder.path}/a.pdf')..writeAsStringSync('content');

    final batch = await readSharedFiles([
      SharedMediaFile(path: file.path, type: SharedMediaType.file),
    ]);

    expect(batch.files.single.bytes, 'content'.codeUnits);
    expect(file.existsSync(), isTrue);
  });
}
