import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:path/path.dart' as p;
import 'package:twake_chat/data/model/media/download_file_response.dart';
import 'package:twake_chat/data/network/media/cancel_exception.dart';
import 'package:twake_chat/data/network/media/media_api.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/utils/exception/logged_out_during_download_exception.dart';
import 'package:twake_chat/utils/manager/storage_directory_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/download_file_extension.dart';

import '../../fake_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const eventId = r'$encrypted:example.org';
  const fileName = 'Secret Plan.pdf';
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;
  late Room room;

  setUpAll(() async {
    final client = await getClient();
    room = Room(id: '!room:example.org', client: client);
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('download_file_ext_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          pathProviderChannel,
          (_) async => tempDir.path,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    tempDir.deleteSync(recursive: true);
  });

  Future<FileInfo?> downloadAndDecrypt(
    Uint8List plain,
    String fileName, {
    Room? inRoom,
  }) async {
    final encrypted = await MatrixFile(bytes: plain, name: fileName).encrypt();
    final encryptedPath = await StorageDirectoryManager.instance
        .getFilePathInAppDownloads(eventId: eventId, fileName: fileName);
    await File(encryptedPath).create(recursive: true);
    await File(encryptedPath).writeAsBytes(encrypted.data);
    final event = Event(
      content: {
        'msgtype': MessageTypes.File,
        'body': fileName,
        'info': {'size': plain.length},
        'file': {
          'url': 'mxc://example.org/encrypted',
          'v': 'v2',
          'iv': encrypted.iv,
          'hashes': {'sha256': encrypted.sha256},
          'key': {
            'kty': 'oct',
            'alg': 'A256CTR',
            'ext': true,
            'key_ops': ['encrypt', 'decrypt'],
            'k': encrypted.k,
          },
        },
      },
      type: EventTypes.Message,
      eventId: eventId,
      senderId: '@bob:example.org',
      originServerTs: DateTime.now(),
      room: inRoom ?? room,
    );
    final decryptedPath = await StorageDirectoryManager.instance
        .getDecryptedFilePath(eventId: eventId, fileName: fileName);
    return event.decryptFile(
      FileInfo(fileName, filePath: encryptedPath),
      decryptedPath,
      filename: fileName,
    );
  }

  Event plainFileEvent(Room inRoom, {int? size, String body = fileName}) =>
      Event(
        type: EventTypes.Message,
        content: {
          'msgtype': MessageTypes.File,
          'body': body,
          'url': 'mxc://example.org/plain',
          if (size != null) 'info': {'size': size},
        },
        eventId: eventId,
        senderId: '@bob:example.org',
        originServerTs: DateTime.now(),
        room: inRoom,
      );

  group('decryptFile', () {
    test(
      'decryptFile_whenFileIsNamedDecrypted_writesPlainFileUnderOriginalName',
      () async {
        // Arrange
        final plain = Uint8List.fromList(utf8.encode('plain bytes'));

        // Act
        final result = await downloadAndDecrypt(plain, 'decrypted');

        // Assert
        expect(result?.filePath?.split('/').last, 'decrypted');
        expect(await File(result!.filePath!).readAsBytes(), plain);
      },
    );

    test(
      'decryptFile_whenAttachmentIsEncrypted_writesPlainFileUnderOriginalName',
      () async {
        // Arrange
        final plain = Uint8List.fromList(utf8.encode('%PDF-1.4 secret plan'));

        // Act
        final result = await downloadAndDecrypt(plain, fileName);

        // Assert
        expect(result?.filePath?.split('/').last, fileName);
        expect(await File(result!.filePath!).readAsBytes(), plain);
      },
    );

    test('decryptFile_whenTheClientIsLoggedOut_writesNoPlainFile', () async {
      // Arrange
      final loggedOutRoom = Room(
        id: '!room:example.org',
        client: Client('logged out', database: MockDatabase()),
      );
      final plain = Uint8List.fromList(utf8.encode('%PDF-1.4 secret plan'));
      final decryptedPath = await StorageDirectoryManager.instance
          .getDecryptedFilePath(eventId: eventId, fileName: fileName);

      // Act
      final decrypting = downloadAndDecrypt(
        plain,
        fileName,
        inRoom: loggedOutRoom,
      );

      // Assert
      await expectLater(decrypting, throwsStateError);
      expect(File(decryptedPath).existsSync(), isFalse);
    });
  });

  group('cancelDownloadsInFlight', () {
    tearDown(() {
      if (getIt.isRegistered<MediaAPI>()) getIt.unregister<MediaAPI>();
    });

    test(
      'cancelDownloadsInFlight_beforeTheLogoutSweep_leavesNoDownloadedFile',
      () async {
        // Arrange
        final mediaAPI = _HangingMediaAPI();
        getIt.registerSingleton<MediaAPI>(mediaAPI);
        final event = Event(
          type: EventTypes.Message,
          content: {
            'msgtype': MessageTypes.File,
            'body': fileName,
            'url': 'mxc://example.org/plain',
          },
          eventId: eventId,
          senderId: '@bob:example.org',
          originServerTs: DateTime.now(),
          room: room,
        );
        final downloading = event.getFileInfo();
        await mediaAPI.started.future;

        // Act
        await DownloadFileExtension.cancelDownloadsInFlight();
        await StorageDirectoryManager.instance.deleteDownloadedFiles();
        mediaAPI.finish.complete();

        // Assert
        expect(await downloading, isNull);
        expect(Directory(p.join(tempDir.path, eventId)).existsSync(), isFalse);
      },
    );

    test('getFileInfo_whenTheClientIsLoggedOut_downloadsNothing', () async {
      // Arrange
      final mediaAPI = _HangingMediaAPI();
      getIt.registerSingleton<MediaAPI>(mediaAPI);
      final loggedOutClient = Client(
        'logged out',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      )..homeserver = Uri.parse('https://fakeserver.notexisting');
      final event = plainFileEvent(
        Room(id: '!room:example.org', client: loggedOutClient),
      );

      // Act
      final result = await event.getFileInfo();

      // Assert
      expect(result, isNull);
      expect(mediaAPI.started.isCompleted, isFalse);
    });
  });

  group('getFileInfo', () {
    tearDown(() {
      if (getIt.isRegistered<MediaAPI>()) getIt.unregister<MediaAPI>();
    });

    test(
      'getFileInfo_whenACancelledDownloadDeletesItsFileLate_keepsTheNewFile',
      () async {
        final mediaAPI = _LateDeletingMediaAPI();
        getIt.registerSingleton<MediaAPI>(mediaAPI);
        final event = plainFileEvent(room, size: 3);
        final cancelToken = CancelToken();
        final cancelled = event.getFileInfo(
          cancelToken: cancelToken,
          throwOnError: true,
        );
        await mediaAPI.started.future;

        cancelToken.cancel();
        final result = await event.getFileInfo(throwOnError: true);

        expect(await cancelled, isNull);
        expect(await File(result!.filePath!).readAsBytes(), [4, 5, 6]);
        expect(File(result.filePath!).parent.listSync(), hasLength(1));
      },
    );

    test('getFileInfo_whenTheFileNameIsNearTheLimit_downloadsIt', () async {
      getIt.registerSingleton<MediaAPI>(_WritingMediaAPI());
      final longName = '${'a' * 246}.pdf';

      final result = await plainFileEvent(
        room,
        size: 3,
        body: longName,
      ).getFileInfo(throwOnError: true);

      expect(p.basename(result!.filePath!), longName);
      expect(await File(result.filePath!).readAsBytes(), [4, 5, 6]);
    });

    test(
      'getFileInfo_whenTheFileNameIsTooLong_throwsAndLeavesNoFile',
      () async {
        getIt.registerSingleton<MediaAPI>(_WritingMediaAPI());

        final downloading = plainFileEvent(
          room,
          size: 3,
          body: '${'a' * 256}.pdf',
        ).getFileInfo(throwOnError: true);

        await expectLater(downloading, throwsA(isA<FileSystemException>()));
        expect(tempDir.listSync(recursive: true).whereType<File>(), isEmpty);
      },
    );

    test('getFileInfo_whenTheMediaIsMissing_throwsAndLeavesNoFile', () async {
      getIt.registerSingleton<MediaAPI>(_MissingMediaAPI());

      final downloading = plainFileEvent(room).getFileInfo(throwOnError: true);

      await expectLater(downloading, throwsException);
      expect(tempDir.listSync(recursive: true).whereType<File>(), isEmpty);
    });
  });

  group('deleteDownloadedFilesAtLastLogout', () {
    tearDown(() {
      if (getIt.isRegistered<MediaAPI>()) getIt.unregister<MediaAPI>();
    });

    test(
      'deleteDownloadedFilesAtLastLogout_whenAnAccountLogsInDuringTheWait_keepsTheFiles',
      () async {
        // Arrange
        final mediaAPI = _HangingMediaAPI();
        getIt.registerSingleton<MediaAPI>(mediaAPI);
        final kept = File(
          await StorageDirectoryManager.instance.getDecryptedFilePath(
            eventId: r'$other:example.org',
            fileName: fileName,
          ),
        )..createSync(recursive: true);
        final downloading = plainFileEvent(room).getFileInfo();
        await mediaAPI.started.future;
        var loggedOut = true;

        // Act
        final deleting =
            DownloadFileExtension.deleteDownloadedFilesAtLastLogout(
              isStillLoggedOut: () => loggedOut,
            );
        loggedOut = false;
        await deleting;
        await downloading;

        // Assert
        expect(kept.existsSync(), isTrue);
      },
    );

    test(
      'deleteDownloadedFilesAtLastLogout_whenAnAccountLogsInDuringTheCacheSweep_keepsTheFiles',
      () async {
        // Arrange
        final kept = File(p.join(tempDir.path, r'$new:example.org', 'a.pdf'))
          ..createSync(recursive: true);
        final release = Completer<void>();
        var calls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathProviderChannel, (_) async {
              if (calls++ == 0) await release.future;
              return tempDir.path;
            });
        final sweep = StorageDirectoryManager.instance.deleteFilesCachedBefore(
          DateTime.now().subtract(const Duration(days: 7)),
        );
        var loggedOut = true;

        // Act
        final deleting =
            DownloadFileExtension.deleteDownloadedFilesAtLastLogout(
              isStillLoggedOut: () => loggedOut,
            );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        loggedOut = false;
        release.complete();
        await sweep;
        await deleting;

        // Assert
        expect(kept.existsSync(), isTrue);
      },
    );
  });

  group('writeDecryptedAttachment', () {
    test(
      'writeDecryptedAttachment_whenTheLastLogoutSweepsDuringTheConversion_leavesNoConvertedFile',
      () async {
        // Arrange
        final converting = Completer<void>();
        final convertStarted = Completer<void>();
        final file = MatrixFile(
          bytes: Uint8List.fromList([1, 2, 3]),
          name: 'voice.ogg',
        );
        final writing = plainFileEvent(room).writeDecryptedAttachment(
          file,
          convert: (written) async {
            convertStarted.complete();
            await converting.future;
            return File('${written.path}.caf')
              ..createSync(recursive: true)
              ..writeAsBytesSync([4, 5, 6]);
          },
        );
        await convertStarted.future;

        // Act
        final deleting =
            DownloadFileExtension.deleteDownloadedFilesAtLastLogout(
              isStillLoggedOut: () => true,
            );
        // Without the fix the sweep ends first; with it, it waits.
        await Future.any([
          deleting,
          Future<void>.delayed(const Duration(milliseconds: 200)),
        ]);
        converting.complete();
        final converted = await writing;
        await deleting;

        // Assert
        expect(converted.existsSync(), isFalse);
      },
    );

    test(
      'writeDecryptedAttachment_whenTheClientIsLoggedOut_writesNothing',
      () async {
        // Arrange
        final loggedOutClient = Client('logged out', database: MockDatabase());
        final event = plainFileEvent(
          Room(id: '!room:example.org', client: loggedOutClient),
        );
        final file = MatrixFile(
          bytes: Uint8List.fromList([1, 2, 3]),
          name: 'voice.ogg',
        );

        // Act
        final writing = Future(() => event.writeDecryptedAttachment(file));

        // Assert
        await expectLater(
          writing,
          throwsA(isA<LoggedOutDuringDownloadException>()),
        );
        expect(
          Directory(p.join(tempDir.path, 'decrypted')).existsSync(),
          isFalse,
        );
      },
    );
  });
}

class _HangingMediaAPI implements MediaAPI {
  final started = Completer<void>();
  final finish = Completer<void>();

  @override
  Future<DownloadFileResponse> downloadFileInfo({
    required Uri uriPath,
    required String savePath,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    final file = File(savePath);
    await file.create(recursive: true);
    await file.writeAsBytes([1, 2, 3]);
    started.complete();
    await Future.any([finish.future, ?cancelToken?.whenCancel]);
    if (cancelToken?.isCancelled == true) {
      if (await file.exists()) await file.delete();
      throw CancelRequestException();
    }
    await file.create(recursive: true);
    await file.writeAsBytes([4, 5, 6], mode: FileMode.append);
    return DownloadFileResponse(
      statusCode: 200,
      requestOptions: RequestOptions(),
      savePath: savePath,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LateDeletingMediaAPI implements MediaAPI {
  final started = Completer<void>();
  File? _cancelledFile;

  @override
  Future<DownloadFileResponse> downloadFileInfo({
    required Uri uriPath,
    required String savePath,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    final file = File(savePath);
    await file.create(recursive: true);
    if (_cancelledFile == null) {
      _cancelledFile = file;
      await file.writeAsBytes([1]);
      started.complete();
      await cancelToken!.whenCancel;
      throw CancelRequestException();
    }
    await file.writeAsBytes([4, 5, 6]);
    if (await _cancelledFile!.exists()) await _cancelledFile!.delete();
    return DownloadFileResponse(
      statusCode: 200,
      requestOptions: RequestOptions(),
      savePath: savePath,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MissingMediaAPI implements MediaAPI {
  @override
  Future<DownloadFileResponse> downloadFileInfo({
    required Uri uriPath,
    required String savePath,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async => throw Exception('404');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WritingMediaAPI implements MediaAPI {
  @override
  Future<DownloadFileResponse> downloadFileInfo({
    required Uri uriPath,
    required String savePath,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    final file = File(savePath);
    await file.create(recursive: true);
    await file.writeAsBytes([4, 5, 6]);
    return DownloadFileResponse(
      statusCode: 200,
      requestOptions: RequestOptions(),
      savePath: savePath,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
