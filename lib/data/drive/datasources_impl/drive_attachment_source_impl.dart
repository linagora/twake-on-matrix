import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show CancelToken;
import 'package:matrix/matrix.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:twake_chat/domain/drive/entities/drive_attachment_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/sources/drive_attachment_source.dart';
import 'package:twake_chat/domain/model/extensions/string_extension.dart';
import 'package:twake_chat/utils/manager/storage_directory_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/download_file_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_drive_picker/ui.dart' show HeadlessWebViewDriveUploader;

class DriveAttachmentSourceImpl implements DriveAttachmentSource {
  const DriveAttachmentSourceImpl(this._client);

  static const _eventLoadLimit = Duration(seconds: 30);
  static const _maxBytes = HeadlessWebViewDriveUploader.defaultMaxBytes;
  static const _unknownMimeType = 'application/octet-stream';

  final Client? _client;

  @override
  Future<DriveAttachmentFile> fetchToLocalFile(
    DriveAttachmentRef attachment, {
    required DriveRunCancellation cancellation,
    required Duration idleLimit,
  }) async {
    try {
      return await _fetch(attachment, cancellation, idleLimit);
    } on DriveSaveException {
      rethrow;
    } on Exception catch (error) {
      throw _unavailable(_causeOf(error));
    }
  }

  Future<DriveAttachmentFile> _fetch(
    DriveAttachmentRef attachment,
    DriveRunCancellation cancellation,
    Duration idleLimit,
  ) async {
    final event = await cancellation.guard(() => _load(attachment));
    if (event == null || !_isReadable(event)) throw _unavailable('no file');
    if (event.getFileSize() > _maxBytes) throw const DriveAttachmentTooLarge();
    final downloaded = await _download(event, cancellation, idleLimit);
    if (cancellation.isCancelled) throw const DriveRunCancelled();
    if (downloaded == null) throw _unavailable('not downloaded');
    if (await File(downloaded).length() > _maxBytes) {
      throw const DriveAttachmentTooLarge();
    }
    final name = event.filename.safeFileName;
    final mimeType = event.attachmentMimetype;
    final file = DriveAttachmentFile(
      path: await _copyForUpload(event, downloaded, name),
      name: name,
      mimeType: mimeType.isEmpty
          ? lookupMimeType(name) ?? _unknownMimeType
          : mimeType,
    );
    if (cancellation.isCancelled) {
      await release(file);
      throw const DriveRunCancelled();
    }
    return file;
  }

  @override
  Future<void> release(DriveAttachmentFile file) async {
    try {
      await File(file.path).parent.delete(recursive: true);
    } on PathNotFoundException {
      return;
    }
  }

  Future<Event?> _load(DriveAttachmentRef attachment) async {
    final room = _client?.getRoomById(attachment.roomId);
    final event = await room
        ?.getEventById(attachment.eventId)
        .timeout(_eventLoadLimit);
    final encryption = _client?.encryption;
    return event?.type == EventTypes.Encrypted && encryption != null
        ? encryption.decryptRoomEvent(event!)
        : event;
  }

  bool _isReadable(Event event) =>
      event.canContainAttachment() &&
      event.hasAttachment &&
      event.attachmentMxcUrl != null &&
      !event.isEncryptionDisabled(event.isAttachmentEncrypted) &&
      (!event.isAttachmentEncrypted || _hasFileKey(event));

  bool _hasFileKey(Event event) => switch (event.content['file']) {
    {
      'iv': String _,
      'key': {'k': String _, 'key_ops': final List<Object?> operations},
      'hashes': {'sha256': String _},
    } =>
      operations.contains('decrypt'),
    _ => false,
  };

  Future<String?> _download(
    Event event,
    DriveRunCancellation cancellation,
    Duration idleLimit,
  ) async {
    final cancelToken = CancelToken();
    unawaited(cancellation.whenCancelled.then((_) => cancelToken.cancel()));
    var isTooLarge = false;
    var lastProgress = event.attachmentDownloadProgress;
    final idleCheck = Timer.periodic(idleLimit, (_) {
      final progress = event.attachmentDownloadProgress;
      isTooLarge = isTooLarge || (progress?.bytes ?? 0) > _maxBytes;
      if (isTooLarge || progress == lastProgress) cancelToken.cancel();
      lastProgress = progress;
    });
    try {
      final file = await event.getFileInfo(
        cancelToken: cancelToken,
        throwOnError: true,
      );
      if (isTooLarge) throw const DriveAttachmentTooLarge();
      return file?.filePath;
    } on StateError {
      throw _unavailable('session ended');
    } finally {
      idleCheck.cancel();
    }
  }

  Future<String> _copyForUpload(Event event, String source, String name) async {
    final cached = File(
      await StorageDirectoryManager.instance.getDecryptedFilePath(
        eventId: event.eventId,
        fileName: name,
      ),
    );
    await cached.parent.create(recursive: true);
    final folder = await cached.parent.createTemp('drive-');
    try {
      return (await File(source).copy(p.join(folder.path, name))).path;
    } on FileSystemException {
      await folder.delete(recursive: true);
      rethrow;
    }
  }

  String _causeOf(Exception error) => switch (error) {
    TimeoutException() => 'timeout',
    MatrixException(:final errcode) => errcode,
    FileSystemException() => 'not copied',
    _ => 'failed',
  };

  DriveAttachmentUnavailable _unavailable(String cause) {
    Logs().w('DriveAttachmentSourceImpl::fetchToLocalFile: $cause');
    return const DriveAttachmentUnavailable();
  }
}
