import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/gif/entities/gif.dart';
import 'package:twake_chat/domain/gif/entities/gif_file.dart';
import 'package:twake_chat/domain/gif/entities/gif_page.dart';
import 'package:twake_chat/domain/gif/exceptions/gif_exception.dart';
import 'package:twake_chat/domain/gif/usecases/download_gif_usecase.dart';
import 'package:twake_chat/domain/gif/sources/gif_source.dart';
import 'package:twake_chat/domain/model/file_info/image_file_info.dart';
import 'package:twake_chat/pages/gif_picker/gif_pending_file.dart';

class _FakeGifSource implements GifSource {
  _FakeGifSource(this.answer);

  final Future<GifFile> Function() answer;
  final fetched = <String>[];

  @override
  Future<GifFile> fetchFile(String url) {
    fetched.add(url);
    return answer();
  }

  @override
  Future<String?> searchPlaceholder() => throw UnimplementedError();

  @override
  Future<GifPage> trending({String? cursor, required String locale}) =>
      throw UnimplementedError();

  @override
  Future<GifPage> search(
    String query, {
    String? cursor,
    required String locale,
  }) => throw UnimplementedError();
}

const _cat = Gif(
  id: 'cat',
  title: ' Happy cat ',
  previewUrl: 'https://proxy.example.com/cat.webp',
  url: 'https://proxy.example.com/cat.gif',
  width: 300,
  height: 200,
  bytes: 4096,
);

void main() {
  const pendingFile = GifPendingFile();
  final bytes = Uint8List.fromList([1, 2, 3]);

  test('is shown at once as the GIF it will be', () {
    final source = _FakeGifSource(
      () async => GifFile(bytes: bytes, mimeType: 'image/gif'),
    );

    final pending = pendingFile.startDownload(_cat, DownloadGifUseCase(source));

    expect(pending.fileName, 'Happy cat.gif');
    expect(pending.mimeType, 'image/gif');
    expect(pending.fileSize, 4096);
  });

  test('becomes the downloaded image with its size', () async {
    final source = _FakeGifSource(
      () async => GifFile(bytes: bytes, mimeType: 'image/webp'),
    );

    final file = await pendingFile
        .startDownload(_cat, DownloadGifUseCase(source))
        .resolved;

    expect(source.fetched, ['https://proxy.example.com/cat.gif']);
    expect(file, isA<ImageFileInfo>());
    final image = file as ImageFileInfo;
    expect(image.fileName, 'Happy cat.webp');
    expect(image.bytes, bytes);
    expect(image.mimeType, 'image/webp');
    expect(image.width, 300);
    expect(image.height, 200);
  });

  test(
    'is named GIF and sized by its bytes when the proxy says less',
    () async {
      final source = _FakeGifSource(
        () async => GifFile(bytes: bytes, mimeType: 'image/gif'),
      );
      const untitled = Gif(
        id: 'x',
        title: '  ',
        previewUrl: 'https://proxy.example.com/x.webp',
        url: 'https://proxy.example.com/x.gif',
        width: 0,
        height: 0,
      );

      final pending = pendingFile.startDownload(
        untitled,
        DownloadGifUseCase(source),
      );
      final image = await pending.resolved as ImageFileInfo;

      expect(pending.fileName, 'GIF.gif');
      expect(pending.fileSize, 0);
      expect(image.width, isNull);
      expect(image.height, isNull);
    },
  );

  test('downloads again on a retry', () async {
    final source = _FakeGifSource(
      () async => GifFile(bytes: bytes, mimeType: 'image/gif'),
    );
    final pending = pendingFile.startDownload(_cat, DownloadGifUseCase(source));

    await pending.resolved;
    await pending.retry!();

    expect(source.fetched, hasLength(2));
  });

  test('fails as the download failed', () async {
    final source = _FakeGifSource(() async => throw const GifDownloadFailed());

    await expectLater(
      pendingFile.startDownload(_cat, DownloadGifUseCase(source)).resolved,
      throwsA(isA<GifDownloadFailed>()),
    );
  });
}
