import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/presentation/extensions/shared_media_file_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';

/// Need (PR #4081, thread on shared_media_file_extension.dart): on Android the
/// plugin copies each shared file in clear into `cache/shared_files/`. Once its
/// bytes are read, the copy must be gone; the file of the user, anywhere else,
/// must never be touched; a copy that cannot be deleted must not fail the share.
///
/// Needs the seam `PlatformInfos.isTestingForAndroid` (like `isTestingForIOS`),
/// since `Platform.isAndroid` is false on the machine that runs the tests.
/// The cache directory of the app, where the plugin copies the shared files.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.temporaryPath);

  final String temporaryPath;

  @override
  Future<String?> getTemporaryPath() async => temporaryPath;
}

void main() {
  late Directory dir;
  late PathProviderPlatform originalPathProvider;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('shared_files_android');
    PlatformInfos.isTestingForAndroid = true;
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(dir.path);
  });
  tearDown(() {
    PathProviderPlatform.instance = originalPathProvider;
    PlatformInfos.isTestingForAndroid = false;
    Process.runSync('chmod', ['-R', 'u+w', dir.path]);
    dir.deleteSync(recursive: true);
  });

  File fileIn(String folderName, String name, String content) {
    final folder = Directory('${dir.path}/$folderName')
      ..createSync(recursive: true);
    return File('${folder.path}/$name')..writeAsStringSync(content);
  }

  SharedMediaFile entry(File file) =>
      SharedMediaFile(path: file.path, type: SharedMediaType.file);

  test('the copy of the plugin is deleted once read, and the bytes are '
      'still right', () async {
    final copy = fileIn(
      ReceiveSharingIntent.androidSharedFilesFolder,
      'a.pdf',
      'secret content',
    );

    final batch = await readSharedFiles([entry(copy)]);

    expect(batch.files.single.bytes, 'secret content'.codeUnits);
    expect(batch.files.single.name, 'a.pdf');
    expect(copy.existsSync(), isFalse);
  });

  test('every copy of a share of several files is deleted', () async {
    final a = fileIn(ReceiveSharingIntent.androidSharedFilesFolder, 'a', 'A');
    final b = fileIn(ReceiveSharingIntent.androidSharedFilesFolder, 'b', 'B');

    final batch = await readSharedFiles([entry(a), entry(b)]);

    expect(batch.files.map((f) => f.bytes), ['A'.codeUnits, 'B'.codeUnits]);
    expect(a.existsSync(), isFalse);
    expect(b.existsSync(), isFalse);
  });

  test(
    'a file outside the cache folder of the plugin is never deleted',
    () async {
      final mine = fileIn('Documents', 'mine.pdf', 'my file');

      final batch = await readSharedFiles([entry(mine)]);

      expect(batch.files.single.bytes, 'my file'.codeUnits);
      expect(mine.existsSync(), isTrue);
    },
  );

  test('a copy that cannot be deleted does not fail the share', () async {
    final copy = fileIn(
      ReceiveSharingIntent.androidSharedFilesFolder,
      'a.pdf',
      'content',
    );
    // A folder without write permission refuses the deletion of its files.
    Process.runSync('chmod', ['a-w', copy.parent.path]);

    final batch = await readSharedFiles([entry(copy)]);

    expect(batch.files.single.bytes, 'content'.codeUnits);
    expect(batch.unreadableCount, 0);
    expect(copy.existsSync(), isTrue);
  });

  test(
    'a shared video leaves neither its copy nor its thumbnail behind',
    () async {
      final video = fileIn(
        ReceiveSharingIntent.androidSharedFilesFolder,
        'v.mp4',
        'video',
      );
      final thumb = fileIn(
        ReceiveSharingIntent.androidSharedFilesFolder,
        'v.jpg',
        'thumb',
      );

      final batch = await readSharedFiles([
        SharedMediaFile(
          path: video.path,
          thumbnail: thumb.path,
          type: SharedMediaType.video,
        ),
      ]);

      expect(batch.files.single.bytes, 'video'.codeUnits);
      expect(video.existsSync(), isFalse);
      expect(thumb.existsSync(), isFalse);
    },
  );

  test(
    'a thumbnail outside the cache folder of the plugin is left alone',
    () async {
      final video = fileIn(
        ReceiveSharingIntent.androidSharedFilesFolder,
        'v.mp4',
        'video',
      );
      final thumb = fileIn('Pictures', 'mine.jpg', 'my picture');

      await readSharedFiles([
        SharedMediaFile(
          path: video.path,
          thumbnail: thumb.path,
          type: SharedMediaType.video,
        ),
      ]);

      expect(video.existsSync(), isFalse);
      expect(thumb.existsSync(), isTrue);
    },
  );

  test('a file at the root of the filesystem, with no parent folder name, '
      'is counted as not opened instead of failing the share', () async {
    final batch = await readSharedFiles([
      SharedMediaFile(path: '/x.pdf', type: SharedMediaType.file),
    ]);

    expect(batch.files, isEmpty);
    expect(batch.unreadableCount, 1);
  });

  test('on Android too, a failing file leaves the others shared', () async {
    final ok = fileIn('Documents', 'ok.pdf', 'fine');

    final batch = await readSharedFiles([
      entry(ok),
      SharedMediaFile(path: '${dir.path}/gone.pdf', type: SharedMediaType.file),
    ]);

    expect(batch.files.map((f) => f.name), ['ok.pdf']);
    expect(batch.unreadableCount, 1);
  });

  test('a copy of the plugin that cannot be read is deleted all the same and '
      'counted as not opened', () async {
    final copy = fileIn(
      ReceiveSharingIntent.androidSharedFilesFolder,
      'a.pdf',
      'content',
    );
    Process.runSync('chmod', ['000', copy.path]);

    final batch = await readSharedFiles([entry(copy)]);

    expect(batch.files, isEmpty);
    expect(batch.unreadableCount, 1);
    expect(copy.existsSync(), isFalse);
  });

  test('a file of the user in another folder also called shared_files is '
      'left alone', () async {
    final mine = fileIn(
      'Documents/${ReceiveSharingIntent.androidSharedFilesFolder}',
      'x.pdf',
      'my file',
    );

    final batch = await readSharedFiles([entry(mine)]);

    expect(batch.files.single.bytes, 'my file'.codeUnits);
    expect(mine.existsSync(), isTrue);
  });
}
