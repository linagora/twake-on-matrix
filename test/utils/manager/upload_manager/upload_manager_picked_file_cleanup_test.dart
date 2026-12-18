// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';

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
import 'package:twake_chat/utils/manager/upload_manager/models/retry_upload_result.dart';
import 'package:twake_chat/utils/manager/upload_manager/models/upload_file_info.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_worker_queue.dart';
import 'package:twake_chat/utils/task_queue/task.dart';

import '../../../fake_client.dart';
import '../../../lenient_database.dart';

class _RecordingQueue extends UploadWorkerQueue {
  final List<Task> added = [];

  @override
  Future addTask(Task task, {bool isFirstPriority = false}) async {
    added.add(task);
  }

  @override
  void clearTaskInQueue(String taskId) =>
      added.removeWhere((task) => task.id == taskId);
}

class _FakeMediaApi extends Mock implements MediaAPI {
  bool failNextUpload = false;

  @override
  Future<UploadFileResponse> uploadFileMobile({
    required FileInfo fileInfo,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    if (failNextUpload) {
      failNextUpload = false;
      throw MatrixException.fromJson({
        'errcode': 'M_UNKNOWN',
        'error': 'network down',
      });
    }
    return const UploadFileResponse(contentUri: 'mxc://fakeServer/file');
  }
}

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.path);

  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  late Room room;
  late _RecordingQueue queue;
  late _FakeMediaApi mediaApi;
  late UploadManager manager;
  late Directory tempDir;
  late Directory pickerCache;
  late PathProviderPlatform originalPathProvider;

  setUpAll(() async {
    queue = _RecordingQueue();
    getIt.registerSingleton<UploadWorkerQueue>(queue);
    mediaApi = _FakeMediaApi();
    getIt.registerSingleton<MediaAPI>(mediaApi);
    tempDir = await Directory.systemTemp.createTemp('picked_file_cleanup');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);

    final client = await getClient(database: LenientDatabase());
    room = Room(
      client: client,
      id: '!1234:fakeServer.notExisting',
      membership: Membership.join,
    );
    manager = UploadManager();
  });

  tearDownAll(() async {
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
    await GetIt.I.reset();
  });

  setUp(() async {
    queue.added.clear();
    mediaApi.failNextUpload = false;
    pickerCache = await Directory(
      '${tempDir.path}/file_picker/${DateTime.now().microsecondsSinceEpoch}',
    ).create(recursive: true);
  });

  Future<void> runQueuedSends() async {
    while (queue.added.isNotEmpty) {
      final task = queue.added.removeAt(0);
      await task.runnable();
      task.onTaskCompleted?.call();
      await pumpEventQueue();
    }
  }

  File pickedFile(String name) =>
      File('${pickerCache.path}/$name')..writeAsBytesSync([1, 2, 3]);

  Future<String> send(File file, {required bool copiedForSend}) async {
    await manager.uploadFileMobile(
      room: room,
      fileInfos: [FileInfo(file.uri.pathSegments.last, filePath: file.path)],
      copiedForSend: copiedForSend,
    );
    return queue.added.last.id!;
  }

  Event failedEvent(String txid) => Event(
    senderId: room.client.userID!,
    type: EventTypes.Message,
    room: room,
    eventId: txid,
    status: EventStatus.error,
    content: {'msgtype': MessageTypes.File, 'body': 'doc.pdf'},
    originServerTs: DateTime.now(),
  );

  test('a copy made for the send is gone once the file is sent', () async {
    final file = pickedFile('doc.pdf');

    await send(file, copiedForSend: true);
    await runQueuedSends();

    expect(file.existsSync(), isFalse);
  });

  test('a copy made for the send stays while the send failed, for the '
      'retry', () async {
    final file = pickedFile('doc.pdf');
    mediaApi.failNextUpload = true;

    await send(file, copiedForSend: true);
    await runQueuedSends();

    expect(file.existsSync(), isTrue);
  });

  test('a copy made for the send is gone once a retry sends it', () async {
    final file = pickedFile('doc.pdf');
    mediaApi.failNextUpload = true;
    final txid = await send(file, copiedForSend: true);
    await runQueuedSends();

    final result = await manager.retryUpload(failedEvent(txid));
    await runQueuedSends();

    expect(result, RetryUploadResult.started);
    expect(file.existsSync(), isFalse);
  });

  test('a file the send did not copy is never deleted', () async {
    final file = pickedFile('doc.pdf');

    await send(file, copiedForSend: false);
    await runQueuedSends();

    expect(file.existsSync(), isTrue);
  });

  test('a retry after a restart still knows the file is a copy', () {
    final info = UploadFileInfo(
      txid: 'txid',
      createdAt: DateTime.now(),
      uploadStateStreamController: StreamController(),
      cancelToken: CancelToken(),
      copiedForSend: true,
    );

    expect(UploadFileInfo.fromJson(info.toJson()).copiedForSend, isTrue);
  });
}
