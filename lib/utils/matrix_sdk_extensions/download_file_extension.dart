import 'dart:async';
import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/data/network/exception/dio_duplicate_download_exception.dart';
import 'package:twake_chat/data/network/media/cancel_exception.dart';
import 'package:twake_chat/data/network/media/media_api.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/exception/logged_out_during_download_exception.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/utils/manager/download_manager/download_file_state.dart';
import 'package:twake_chat/utils/manager/storage_directory_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:matrix/matrix.dart';

extension DownloadFileExtension on Event {
  static final _downloadsInFlight = <String, Future<void>>{};
  static final _progress = <Uri, ({int download, int bytes})>{};
  static final _cancelTokensInFlight = <CancelToken>{};
  static final _writesInFlight = <Future<void>>{};
  static int _partCount = 0;

  static Future<void> cancelDownloadsInFlight() async {
    for (final token in _cancelTokensInFlight.toList()) {
      token.cancel();
    }
    await Future.wait([..._downloadsInFlight.values, ..._writesInFlight]);
  }

  /// [isStillLoggedOut] is read again after the wait: an account can log in
  /// meanwhile and own the files.
  static Future<void> deleteDownloadedFilesAtLastLogout({
    required bool Function() isStillLoggedOut,
  }) async {
    await cancelDownloadsInFlight();
    await StorageDirectoryManager.instance.waitForCacheSweeps();
    if (!isStillLoggedOut()) return;
    await StorageDirectoryManager.instance.deleteDownloadedFiles();
  }

  Future<File> writeDecryptedAttachment(
    MatrixFile file, {
    Future<File> Function(File written)? convert,
  }) {
    if (!room.client.isLogged()) {
      throw const LoggedOutDuringDownloadException();
    }
    final writing = StorageDirectoryManager.instance
        .writeDecryptedFile(eventId: eventId, file: file)
        .then<File>((written) => convert == null ? written : convert(written));
    final done = writing.then<void>((_) {}, onError: (_) {});
    _writesInFlight.add(done);
    return writing.whenComplete(() => _writesInFlight.remove(done));
  }

  ({int download, int bytes})? get attachmentDownloadProgress =>
      _progress[attachmentMxcUrl];

  bool canContainAttachment() {
    return [EventTypes.Message, EventTypes.Sticker].contains(type);
  }

  bool isSending() {
    return status.isSending;
  }

  Uri? getAttachmentOrThumbnailMxcUrl({bool getThumbnail = false}) {
    return attachmentOrThumbnailMxcUrl(getThumbnail: getThumbnail);
  }

  bool isEncryptionDisabled(bool isEncrypted) {
    return isEncrypted && !room.client.encryptionEnabled;
  }

  int getFileSize({bool getThumbnail = false}) {
    final size = getThumbnail ? thumbnailInfoMap['size'] : infoMap['size'];
    return size is int ? size : 0;
  }

  Future<FileInfo?> downloadOrRetrieveAttachment(
    Uri mxcUrl,
    String savePath, {
    required StreamController<Either<Failure, Success>>?
    downloadStreamController,
    ProgressCallback? progressCallback,
    bool getThumbnail = false,
    CancelToken? cancelToken,
    required String filename,
    bool throwOnError = false,
  }) async {
    if (cancelToken?.isCancelled == true) return null;
    final ownToken = CancelToken();
    cancelToken?.whenCancel.then((_) => ownToken.cancel());
    _cancelTokensInFlight.add(ownToken);
    try {
      final downloadLink = await Future.any<Uri?>([
        mxcUrl.getDownloadUri(room.client),
        ownToken.whenCancel.then((_) => null),
      ]);
      if (downloadLink == null) return null;
      final downloadKey = downloadLink.toString();
      for (
        var inFlight = _downloadsInFlight[downloadKey];
        inFlight != null && !ownToken.isCancelled;
        inFlight = _downloadsInFlight[downloadKey]
      ) {
        await Future.any([inFlight, ownToken.whenCancel]);
      }
      // The last logout cancels the downloads in flight, then deletes them.
      if (ownToken.isCancelled || !room.client.isLogged()) return null;
      final done = Completer<void>();
      _downloadsInFlight[downloadKey] = done.future;
      try {
        return await _downloadOrRetrieve(
          mxcUrl,
          downloadLink,
          savePath,
          downloadStreamController: downloadStreamController,
          progressCallback: progressCallback,
          getThumbnail: getThumbnail,
          cancelToken: ownToken,
          filename: filename,
          throwOnError: throwOnError,
        );
      } finally {
        _downloadsInFlight.remove(downloadKey);
        _progress.remove(mxcUrl);
        done.complete();
      }
    } finally {
      _cancelTokensInFlight.remove(ownToken);
    }
  }

  Future<FileInfo?> _downloadOrRetrieve(
    Uri mxcUrl,
    Uri downloadLink,
    String savePath, {
    required StreamController<Either<Failure, Success>>?
    downloadStreamController,
    ProgressCallback? progressCallback,
    required bool getThumbnail,
    CancelToken? cancelToken,
    required String filename,
    required bool throwOnError,
  }) async {
    if (getThumbnail ? isThumbnailEncrypted : isAttachmentEncrypted) {
      final decryptedPath = await StorageDirectoryManager.instance
          .getDecryptedFilePath(eventId: eventId, fileName: filename);
      final decryptedFile = File(decryptedPath);

      if (await decryptedFile.exists()) {
        final decryptedFileLength = await decryptedFile.length();
        if (decryptedFileLength > 0) {
          downloadStreamController?.add(
            Right(DownloadNativeFileSuccessState(filePath: decryptedPath)),
          );
          return FileInfo(filename, filePath: decryptedPath);
        } else {
          await decryptedFile.delete();
        }
      }
    }

    final attachment = File(savePath);
    Logs().d(
      'DownloadFileExtension::downloadOrRetrieveAttachment(): downloadLink = $downloadLink',
    );

    final attachmentExists = await attachment.exists();

    bool needsDownload = true;

    if (attachmentExists) {
      final actualSize = await attachment.length();
      final expectedSize = getFileSize(getThumbnail: getThumbnail);
      if ((expectedSize > 0 && actualSize == expectedSize) ||
          (expectedSize <= 0 && actualSize > 0)) {
        needsDownload = false;
      } else {
        await attachment.delete();
      }
    }

    if (needsDownload) {
      final download = _partCount++;
      final part = File('${attachment.parent.path}/$download.part');
      try {
        final mediaAPI = getIt<MediaAPI>();
        final downloadResponse = await mediaAPI.downloadFileInfo(
          uriPath: downloadLink,
          savePath: part.path,
          onReceiveProgress: (receive, total) {
            if (receive > 0) {
              _progress[mxcUrl] = (download: download, bytes: receive);
            }
            progressCallback?.call(receive, total);
            downloadStreamController?.add(
              Right(DownloadingFileState(receive: receive, total: total)),
            );
          },
          cancelToken: cancelToken,
        );
        final status = downloadResponse.statusCode ?? 0;
        if (status < 200 || status >= 300 || !await part.exists()) {
          throw Exception(
            'Download failed (status: ${downloadResponse.statusCode}): $filename',
          );
        }
        await part.rename(savePath);
      } catch (e) {
        if (e is CancelRequestException) {
          Logs().i("downloadOrRetrieveAttachment: user cancel the download");
        } else if (e is DioDuplicateDownloadException) {
          Logs().i("downloadOrRetrieveAttachment: duplicate request");
        } else {
          Logs().e("downloadOrRetrieveAttachment: $e");
          try {
            await part.delete();
          } on FileSystemException catch (_) {}
          downloadStreamController?.add(
            Left(DownloadFileFailureState(exception: e)),
          );
          if (throwOnError) rethrow;
        }
        return null;
      }
    }

    final fileInfo = FileInfo(filename, filePath: savePath);

    final decryptedFileInfo = await _handleDownloadFileDone(
      mxcUrl: mxcUrl,
      fileInfo: fileInfo,
      savePath: savePath,
      filename: filename,
      streamController: downloadStreamController,
      getThumbnail: getThumbnail,
      throwOnError: throwOnError,
    );

    return decryptedFileInfo ?? fileInfo;
  }

  Future<FileInfo?> _handleDownloadFileDone({
    required Uri mxcUrl,
    required String savePath,
    required String filename,
    required FileInfo fileInfo,
    bool getThumbnail = false,
    StreamController<Either<Failure, Success>>? streamController,
    bool throwOnError = false,
  }) async {
    Logs().i('DownloadFileExtension::_handleDownloadFileDone(): $mxcUrl');
    if (isAttachmentEncrypted) {
      return await _handleEncryptedFileEvent(
        mxcUrl: mxcUrl,
        streamController: streamController,
        fileInfo: fileInfo,
        savePath: savePath,
        filename: filename,
        getThumbnail: getThumbnail,
        throwOnError: throwOnError,
      );
    } else {
      streamController?.add(
        Right(DownloadNativeFileSuccessState(filePath: savePath)),
      );
      return null;
    }
  }

  Future<FileInfo?> _handleEncryptedFileEvent({
    required Uri mxcUrl,
    required FileInfo fileInfo,
    required String savePath,
    required String filename,
    bool getThumbnail = false,
    StreamController<Either<Failure, Success>>? streamController,
    bool throwOnError = false,
  }) async {
    streamController?.add(const Right(DecryptingFileState()));
    try {
      final decryptedPath = await StorageDirectoryManager.instance
          .getDecryptedFilePath(eventId: eventId, fileName: filename);

      final decryptedFile = await decryptFile(
        fileInfo,
        decryptedPath,
        filename: filename,
        getThumbnail: getThumbnail,
      );
      if (decryptedFile == null) {
        throw Exception('DownloadManager::download(): decryptedFile is null');
      }
      streamController?.add(
        Right(DownloadNativeFileSuccessState(filePath: decryptedPath)),
      );

      // Delete the encrypted file to save space
      await _clearEncryptedFile(savePath: savePath);

      return decryptedFile;
    } catch (e) {
      Logs().e('DownloadManager::_handleEncryptedFileEvent(): $e');
      streamController?.add(Left(DownloadFileFailureState(exception: e)));
      if (throwOnError) rethrow;
      return null;
    }
  }

  Future<void> _clearEncryptedFile({required String savePath}) async {
    try {
      final encryptedFile = File(savePath);
      if (await encryptedFile.exists()) {
        await encryptedFile.delete();
      }
    } catch (e) {
      Logs().e('_clearEncryptedFile(): $e');
    }
  }

  // Decrypt the file if it's encrypted.
  Future<FileInfo?> decryptFile(
    FileInfo? fileInfo,
    String decryptedPath, {
    required String filename,
    bool getThumbnail = false,
  }) async {
    if (fileInfo == null) {
      throw ArgumentError.notNull('fileInfo');
    }

    if (fileInfo.filePath == null) {
      throw StateError('decryptFile: fileInfo.filePath is null');
    }

    final fileMap = getThumbnail ? infoMap['thumbnail_file'] : content['file'];
    if (fileMap is! Map<String, dynamic> ||
        fileMap['key'] is! Map<String, dynamic> ||
        fileMap['key']['key_ops'] == null ||
        fileMap['hashes'] is! Map<String, dynamic>) {
      throw StateError(
        'decryptFile: Missing encryption metadata in event content',
      );
    }
    if (!fileMap['key']['key_ops'].contains('decrypt')) {
      throw StateError("decryptFile: Missing 'decrypt' in 'key_ops'.");
    }

    final encryptedBytes = await File(fileInfo.filePath!).readAsBytes();

    final encryptedFile = EncryptedFile(
      data: encryptedBytes,
      iv: fileMap['iv'],
      k: fileMap['key']['k'],
      sha256: fileMap['hashes']['sha256'],
    );

    final decryptedBytes = await room.client.nativeImplementations.decryptFile(
      encryptedFile,
    );

    if (decryptedBytes == null) {
      throw Exception('decryptFile: Unable to decrypt file');
    }
    // The last logout may have deleted the decrypted files meanwhile.
    if (!room.client.isLogged()) {
      throw StateError('decryptFile: the session ended during decryption');
    }

    final decryptedFile = File(decryptedPath);
    await decryptedFile.create(recursive: true);
    await decryptedFile.writeAsBytes(decryptedBytes);

    return FileInfo(filename, filePath: decryptedPath);
  }

  Future<FileInfo?> getFileInfo({
    bool getThumbnail = false,
    StreamController<Either<Failure, Success>>? downloadStreamController,
    ProgressCallback? progressCallback,
    CancelToken? cancelToken,
    bool throwOnError = false,
  }) async {
    if (!canContainAttachment()) {
      throw ("getFileInfo: This event has the type '$type' and so it can't contain an attachment.");
    }

    if (isSending()) {
      final localFile = room.sendingFilePlaceholders[eventId];
      if (localFile != null) return FileInfo.fromMatrixFile(localFile);
    }
    getThumbnail = getThumbnail && hasThumbnail;

    final mxcUrl = getAttachmentOrThumbnailMxcUrl(getThumbnail: getThumbnail);
    if (mxcUrl == null) {
      throw "getFileInfo: This event hasn't any attachment or thumbnail.";
    }

    if (getThumbnail && thumbnailMimetype.startsWith('image') != true) {
      throw ('getFileInfo: This event has a thumbnail but it is not an image.');
    }

    final isFileEncrypted = getThumbnail
        ? isThumbnailEncrypted
        : isAttachmentEncrypted;
    if (isEncryptionDisabled(isFileEncrypted)) {
      throw ('getFileInfo: Encryption is not enabled in your Client.');
    }

    final filename = getThumbnail ? thumbnailFilename : this.filename;
    return downloadOrRetrieveAttachment(
      mxcUrl,
      await StorageDirectoryManager.instance.getFilePathInAppDownloads(
        eventId: eventId,
        fileName: filename,
      ),
      downloadStreamController: downloadStreamController,
      getThumbnail: getThumbnail,
      progressCallback: progressCallback,
      cancelToken: cancelToken,
      filename: filename,
      throwOnError: throwOnError,
    );
  }
}
