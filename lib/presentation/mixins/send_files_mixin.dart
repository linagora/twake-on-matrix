import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_send_target.dart';
import 'package:file_picker/file_picker.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/extensions/xfile/xfile_extension.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/domain/model/file_info/image_file_info.dart';
import 'package:twake_chat/domain/model/file_info/video_file_info.dart';
import 'package:twake_chat/pages/chat/chat_actions.dart';
import 'package:twake_chat/pages/chat/send_media_native_dialog/send_media_native_dialog.dart';
import 'package:twake_chat/presentation/model/file/file_asset_entity.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/mime_type_uitls.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' as native_picker;
import 'package:linagora_design_flutter/images_picker/images_picker.dart';
import 'package:matrix/matrix.dart';
import 'package:mime/mime.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

/// Presents the preview + caption sheet for natively-picked media and resolves
/// to the user's choice (`null` = cancelled). Injectable so unit tests can drive
/// the post-pick path without a widget tree.
typedef SendMediaNativeDialogPresenter =
    Future<SendMediaNativeResult?> Function(
      BuildContext context, {
      required List<FileInfo> files,
      Room? room,
      String? pendingText,
    });

mixin SendFilesMixin {
  /// Defaults to the real full-screen dialog; overridden in tests.
  @visibleForTesting
  SendMediaNativeDialogPresenter mediaCaptionDialogPresenter =
      SendMediaNativeDialog.show;

  /// Opens the OS-native media picker via `image_picker.pickMultipleMedia()`:
  /// PHPickerViewController on iOS, the Android Photo Picker on Android 13+.
  /// Both run out-of-process, so no photo-library permission prompt is needed,
  /// and both provide the system albums/search/multi-select UI (WhatsApp-style).
  ///
  /// Selected media are mapped to typed [FileInfo] and pushed through the
  /// existing mobile upload pipeline ([UploadManager.uploadFileMobile]), which
  /// handles msgType detection, thumbnails, compression, HEIC→JPG and encryption.
  Future<void> pickAndSendMediaNative(
    BuildContext context, {
    Room? room,
    String? caption,
    Event? inReplyTo,
    ThreadSendTarget? thread,
    VoidCallback? onSendCallback,
  }) async {
    if (room == null) return;
    final List<native_picker.XFile> files;
    try {
      files = await native_picker.ImagePicker().pickMultipleMedia();
    } on PlatformException catch (e, s) {
      Logs().e('SendFilesMixin::pickAndSendMediaNative(): $e', e, s);
      return;
    } catch (e, s) {
      // Any non-platform error (e.g. unexpected plugin failure) must not bubble
      // up as an unhandled async error on this user-triggered path.
      Logs().e('SendFilesMixin::pickAndSendMediaNative(): $e', e, s);
      return;
    }
    if (files.isEmpty) return;
    final fileInfos = files.map(_xFileToFileInfo).toList();

    // Show a preview + caption sheet (WhatsApp-style) before sending. The
    // [pendingText] (input-bar draft) prefills the caption; the dialog returns
    // the final batch caption and the possibly-trimmed file list. A null result
    // means the user cancelled → nothing is sent.
    if (!context.mounted) return;
    final result = await mediaCaptionDialogPresenter(
      context,
      files: fileInfos,
      room: room,
      pendingText: caption,
    );
    if (result == null || result.files.isEmpty) return;

    // Await the queueing pass so [onSendCallback] (clears draft/reply, scrolls)
    // runs after the placeholder events are in the timeline, not before the
    // upload begins — keeps ordering deterministic and shrinks the window where
    // the callback's async work could race a widget dispose.
    final uploadManager = _uploadManager;
    await uploadManager.uploadFileMobile(
      room: room,
      fileInfos: result.files,
      caption: result.caption,
      inReplyTo: inReplyTo,
      thread: thread,
    );
    onSendCallback?.call();
  }

  /// Maps a picked [native_picker.XFile] to the typed [FileInfo] expected by
  /// the upload pipeline. Returning [ImageFileInfo]/[VideoFileInfo] (rather than
  /// a bare [FileInfo]) is what lets `sendFileEventMobile` run HEIC→JPG
  /// conversion and thumbnail generation, which are gated on the concrete type.
  FileInfo _xFileToFileInfo(native_picker.XFile file) {
    final mimeType = MimeTypeUitls.getTwakeMimeType(file.name);
    return switch (mimeType.msgTypeFromMime) {
      MessageTypes.Image => ImageFileInfo(
        file.name,
        filePath: file.path,
        customMimeType: mimeType,
      ),
      MessageTypes.Video => VideoFileInfo(
        file.name,
        filePath: file.path,
        customMimeType: mimeType,
      ),
      _ => FileInfo(file.name, filePath: file.path, customMimeType: mimeType),
    };
  }

  Future<void> sendMedia(
    ImagePickerGridController imagePickerController, {
    String? caption,
    Room? room,
    Event? inReplyTo,
    ThreadSendTarget? thread,
  }) async {
    if (room == null) {
      return;
    }
    final selectedAssets = imagePickerController.sortedSelectedAssets;
    final uploadManger = _uploadManager;
    uploadManger.uploadMediaMobile(
      room: room,
      entities: selectedAssets.map<FileAssetEntity>((entity) {
        return FileAssetEntity.createAssetEntity(entity.asset);
      }).toList(),
      caption: caption,
      inReplyTo: inReplyTo,
      thread: thread,
    );
  }

  void sendFileAction(
    BuildContext context, {
    Room? room,
    List<FileInfo>? fileInfos,
    VoidCallback? onSendFileCallback,
    Event? inReplyTo,
    ThreadSendTarget? thread,
    bool popContext = true,
  }) async {
    if (room == null) return;
    // [popContext] closes the legacy media-picker bottom sheet. When invoked
    // from the new input-bar popup menu there is no sheet to close, so the
    // caller passes false to avoid popping the chat route.
    if (popContext) Navigator.pop(context);
    final picked = fileInfos == null;
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      readSequential: true,
    );
    fileInfos ??= result?.xFiles.map((file) {
      return FileInfo(file.name, filePath: file.path);
    }).toList();

    if (fileInfos == null || fileInfos.isEmpty) return;
    // Await the queueing pass before clearing composer/reply state so the
    // callback runs after the placeholder events exist, mirroring
    // [pickAndSendMediaNative] and avoiding a callback-vs-dispose race.
    final uploadManger = _uploadManager;
    await uploadManger.uploadFileMobile(
      room: room,
      fileInfos: fileInfos,
      inReplyTo: inReplyTo,
      thread: thread,
      copiedForSend: picked,
    );
    onSendFileCallback?.call();
  }

  Future<List<MatrixFile>> pickFilesFromSystem() async {
    final result = await FilePicker.platform.pickFiles(
      withData: true,
      allowMultiple: true,
      readSequential: true,
    );
    if (result == null || result.xFiles.isEmpty) return [];
    return await Future.wait(
      result.xFiles.map((file) => file.toMatrixFileOnWeb()),
    );
  }

  void onPickerTypeClick({
    required BuildContext context,
    Room? room,
    required PickerType type,
    VoidCallback? onSendFileCallback,
    Event? inReplyTo,
    ThreadSendTarget? thread,
  }) async {
    switch (type) {
      case PickerType.gallery:
        break;
      case PickerType.documents:
        sendFileAction(
          context,
          room: room,
          onSendFileCallback: onSendFileCallback,
          inReplyTo: inReplyTo,
          thread: thread,
        );
        break;
      case PickerType.location:
        break;
      case PickerType.contact:
        break;
    }
  }

  UploadManager get _uploadManager => getIt.get<UploadManager>();

  Future<void> sendPastedImagesNative(
    BuildContext context, {
    Room? room,
    required List<MatrixFile> images,
    String? caption,
    Event? inReplyTo,
    VoidCallback? onSendCallback,
  }) async {
    if (room == null) return;
    final result = await previewPastedImages(
      context,
      room: room,
      images: images,
      caption: caption,
    );
    if (result == null) return;
    try {
      await _uploadManager.uploadFileMobile(
        room: room,
        fileInfos: result.files,
        caption: result.caption,
        inReplyTo: inReplyTo,
      );
      onSendCallback?.call();
    } catch (e, s) {
      Logs().e('SendFilesMixin::sendPastedImagesNative(): $e', e, s);
      if (!context.mounted) return;
      TwakeSnackBar.show(context, L10n.of(context)!.pasteImageFailed);
    }
  }

  Future<SendMediaNativeResult?> previewPastedImages(
    BuildContext context, {
    Room? room,
    required List<MatrixFile> images,
    String? caption,
  }) async {
    if (images.isEmpty) return null;
    try {
      final fileInfos = await Future.wait(
        images.indexed.map(
          (entry) => _writeToTemporaryFile(entry.$2, entry.$1),
        ),
      );
      if (!context.mounted) return null;
      final result = await mediaCaptionDialogPresenter(
        context,
        files: fileInfos,
        room: room,
        pendingText: caption,
      );
      if (result == null || result.files.isEmpty) return null;
      return result;
    } catch (e, s) {
      Logs().e('SendFilesMixin::previewPastedImages(): $e', e, s);
      if (context.mounted) {
        TwakeSnackBar.show(context, L10n.of(context)!.pasteImageFailed);
      }
      return null;
    }
  }

  // The preview and the upload read media from a path; a pasted image has none.
  Future<FileInfo> _writeToTemporaryFile(MatrixFile image, int index) async {
    final name =
        'pasted_${DateTime.now().microsecondsSinceEpoch}_$index.${_extensionOf(image.mimeType)}';
    final file = File('${(await getTemporaryDirectory()).path}/$name');
    await file.writeAsBytes(image.bytes);
    return ImageFileInfo(
      name,
      filePath: file.path,
      customMimeType: image.mimeType,
      width: (image.info['w'] as num?)?.toInt(),
      height: (image.info['h'] as num?)?.toInt(),
    );
  }

  // `mime` answers `jpe` for JPEG, and the MIME type itself when it has no extension.
  String _extensionOf(String mimeType) {
    if (mimeType == 'image/jpeg' || mimeType == 'image/jpg') return 'jpg';
    final extension = extensionFromMime(mimeType);
    return extension.contains('/') ? mimeType.split('/').last : extension;
  }
}
