import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/presentation/extensions/shared_media_file_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';

class _TooBigFile extends Fake implements File {
  @override
  Future<Uint8List> readAsBytes() async => throw const OutOfMemoryError();
}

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

  test('a file too big to be read in memory is counted as not opened and '
      'the other files are still shared', () async {
    final entries = [readable('a.pdf'), readable('big.mp4'), readable('c.pdf')];

    final batch = await IOOverrides.runZoned(
      () => readSharedFiles(entries),
      createFile: (path) => path.endsWith('big.mp4')
          ? _TooBigFile()
          : Zone.root.run(() => File(path)),
    );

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
