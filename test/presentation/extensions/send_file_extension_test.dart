// ignore_for_file: depend_on_referenced_packages

import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:twake_chat/data/model/media/upload_file_json.dart';
import 'package:twake_chat/data/network/media/media_api.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/presentation/extensions/send_file_extension.dart';
import 'package:twake_chat/presentation/extensions/send_file_fake_event_extension.dart';

import '../../lenient_database.dart';

class _CountingMediaApi extends Mock implements MediaAPI {
  int uploads = 0;

  @override
  Future<UploadFileResponse> uploadFileMobile({
    required FileInfo fileInfo,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    uploads++;
    return const UploadFileResponse(contentUri: 'mxc://fakeServer/file');
  }
}

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.path);

  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;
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
}
