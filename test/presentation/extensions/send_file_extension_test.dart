// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_image_compress_platform_interface/flutter_image_compress_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:image/image.dart' as img;
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:twake_chat/data/model/media/upload_file_json.dart';
import 'package:twake_chat/data/network/media/media_api.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/domain/model/file_info/image_file_info.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/presentation/extensions/send_file_extension.dart';
import 'package:twake_chat/presentation/extensions/send_file_fake_event_extension.dart';

import '../../lenient_database.dart';

class _CountingMediaApi extends Mock implements MediaAPI {
  int uploads = 0;
  final List<FileInfo> files = [];

  @override
  Future<UploadFileResponse> uploadFileMobile({
    required FileInfo fileInfo,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    uploads++;
    files.add(fileInfo);
    return const UploadFileResponse(contentUri: 'mxc://fakeServer/file');
  }
}

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.path);

  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;
}

class _FakeImageCompress extends UnsupportedFlutterImageCompress {
  @override
  Future<Uint8List> compressWithList(
    Uint8List image, {
    int minWidth = 1920,
    int minHeight = 1080,
    int quality = 95,
    int rotate = 0,
    int inSampleSize = 1,
    bool autoCorrectionAngle = true,
    CompressFormat format = CompressFormat.jpeg,
    bool keepExif = false,
  }) async => img.encodeJpg(img.Image(width: 2, height: 2));
}

void main() {
  late Room room;
  late _CountingMediaApi mediaApi;
  late Directory tempDir;
  late PathProviderPlatform originalPathProvider;

  setUpAll(() async {
    mediaApi = _CountingMediaApi();
    getIt.registerSingleton<MediaAPI>(mediaApi);
    tempDir = await Directory.systemTemp.createTemp('send_file_test');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    room = await getLenientRoom('!1234:fakeServer.notExisting');
  });

  tearDownAll(() async {
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
    await GetIt.I.reset();
  });

  test('a file over the server upload limit is not uploaded and its bubble '
      'is marked as failed', () async {
    // FakeMatrixApi announces an upload limit of 50000000 bytes.
    final file = FileInfo('big.bin', bytes: Uint8List(50000001));
    const txid = 'Twake-1-1794209038793';
    final fakeEvent = await room.sendFakeFileInfoEvent(
      file,
      messageType: MessageTypes.File,
      txid: txid,
    );
    await expectLater(
      room.sendFileEventMobile(
        file,
        msgType: MessageTypes.File,
        fakeImageEvent: fakeEvent,
        txid: txid,
      ),
      throwsA(isA<FileTooBigMatrixException>()),
    );

    expect(mediaApi.uploads, 0);
    expect(
      fakeEvent
          .rooms!
          .join!
          .values
          .first
          .timeline!
          .events!
          .first
          .unsigned![messageSendingStatusKey],
      EventStatus.error.intValue,
    );
  });

  group('HEIC photo', () {
    final photo = img.encodePng(img.Image(width: 4, height: 3));

    setUp(() {
      mediaApi.files.clear();
      FakeMatrixApi.calledEndpoints.clear();
    });

    Future<Map<String, Object?>> send(
      String fileName,
      Uint8List bytes, {
      int? shrinkImageMaxDimension,
    }) async {
      final file = ImageFileInfo(fileName, bytes: bytes, width: 4, height: 3);
      final txid = await room.storePlaceholderFileInMem(fileInfo: file);
      final fakeEvent = await room.sendFakeFileInfoEvent(file, txid: txid);
      await room.sendFileEventMobile(
        file,
        fakeImageEvent: fakeEvent,
        txid: txid,
        shrinkImageMaxDimension: shrinkImageMaxDimension,
      );
      final sent = FakeMatrixApi.calledEndpoints.entries.singleWhere(
        (entry) => entry.key.contains('/send/m.room.message/'),
      );
      return jsonDecode(sent.value.single as String) as Map<String, Object?>;
    }

    String? typeOf(Map<String, Object?> content) =>
        (content['info'] as Map<String, Object?>)['mimetype'] as String?;

    for (final (name, sentName) in [
      ('photo.heic', 'photo.jpg'),
      ('IMG_0001.HEIC', 'IMG_0001.jpg'),
      ('photo.heif', 'photo.jpg'),
      ('trip.2026.12.heic', 'trip.2026.12.jpg'),
    ]) {
      test('$name is sent as $sentName with the JPEG type', () async {
        final content = await send(name, photo, shrinkImageMaxDimension: 1600);

        expect(content['filename'], sentName);
        expect(typeOf(content), 'image/jpeg');
        expect(mediaApi.files.first.fileName, sentName);
        expect(mediaApi.files.first.mimeType, 'image/jpeg');
        expect(
          img.JpegDecoder().isValidFile(mediaApi.files.first.bytes!),
          true,
        );
      });
    }

    test('its thumbnail is a JPEG and the copy kept for the sender is the '
        'file that was sent', () async {
      final original = FlutterImageCompressPlatform.instance;
      FlutterImageCompressPlatform.instance = _FakeImageCompress();
      addTearDown(() => FlutterImageCompressPlatform.instance = original);

      final content = await send('kept.heic', photo);

      final info = content['info'] as Map<String, Object?>;
      expect((info['thumbnail_info'] as Map)['mimetype'], 'image/jpeg');
      expect(mediaApi.files, hasLength(2));
      expect(mediaApi.files.last.mimeType, 'image/jpeg');
      final kept = tempDir
          .listSync(recursive: true)
          .whereType<File>()
          .singleWhere((file) => file.path.endsWith('/kept.jpg'));
      expect(kept.readAsBytesSync(), mediaApi.files.first.bytes);
    });

    test('keeps its name and type when it cannot be converted', () async {
      final unreadable = Uint8List.fromList([1, 2, 3]);

      final content = await send('broken.heic', unreadable);

      expect(content['filename'], 'broken.heic');
      expect(typeOf(content), 'image/heic');
      expect(mediaApi.files.first.fileName, 'broken.heic');
      expect(mediaApi.files.first.mimeType, 'image/heic');
      expect(mediaApi.files.first.bytes, unreadable);
    });
  });

  for (final (name, type) in [
    ('photo.jpeg', 'image/jpeg'),
    ('photo.png', 'image/png'),
  ]) {
    test('$name keeps its name, type and bytes', () async {
      mediaApi.files.clear();
      final bytes = img.encodePng(img.Image(width: 4, height: 3));
      final file = ImageFileInfo(name, bytes: bytes, width: 4, height: 3);
      final txid = await room.storePlaceholderFileInMem(fileInfo: file);
      final fakeEvent = await room.sendFakeFileInfoEvent(file, txid: txid);

      await room.sendFileEventMobile(
        file,
        fakeImageEvent: fakeEvent,
        txid: txid,
      );

      expect(mediaApi.files.first.fileName, name);
      expect(mediaApi.files.first.mimeType, type);
      expect(mediaApi.files.first.bytes, bytes);
    });
  }
}
