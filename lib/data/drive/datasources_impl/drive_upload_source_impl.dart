import 'dart:async';

import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/domain/drive/entities/drive_attachment_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/sources/drive_upload_source.dart';
import 'package:twake_drive_picker/core.dart' show WorkplaceIntent;
import 'package:twake_drive_picker/ui.dart';

class DriveUploadSourceImpl implements DriveUploadSource {
  const DriveUploadSourceImpl(this._uploader);

  static const _chatFolderId = 'io.cozy.apps/chat';

  final DriveHeadlessUploader _uploader;

  @override
  Future<DriveSaveOutcome> upload(
    DriveAttachmentFile file, {
    required DriveIntent intent,
    required DriveRunCancellation cancellation,
  }) async {
    if (cancellation.isCancelled) return const DriveSaveCancelled();
    final run = _uploader.start(
      WorkplaceIntent(
        intentId: intent.intentId,
        intentUrl: intent.intentUrl,
        client: intent.client,
      ),
      DriveUploadFile(
        path: file.path,
        name: file.name,
        mimeType: file.mimeType,
        folderId: _chatFolderId,
      ),
    );
    unawaited(
      cancellation.whenCancelled
          .then((_) => run.cancel())
          .onError<Exception>((_, _) => _log('not cancelled')),
    );
    return _outcomeOf(await run.outcome);
  }

  DriveSaveOutcome _outcomeOf(DriveUploadOutcome outcome) => switch (outcome) {
    DriveUploadSaved(:final fileId, :final name) => DriveSaved(
      DriveSavedFile(fileId: fileId, name: name),
    ),
    DriveUploadUnknown() => _unconfirmed(),
    DriveUploadFailed(:final failure) => _unsentOutcomeOf(failure),
  };

  DriveSaveOutcome _unconfirmed() {
    _log('not confirmed');
    return const DriveSaveUnknown();
  }

  DriveSaveOutcome _unsentOutcomeOf(DriveUploadFailure failure) {
    _log(failure.name);
    return switch (failure) {
      DriveUploadFailure.cancelled => const DriveSaveCancelled(),
      DriveUploadFailure.fileUnreadable => const DriveNotSaved(
        DriveSaveFailure.attachmentUnavailable,
      ),
      DriveUploadFailure.tooLarge => const DriveNotSaved(
        DriveSaveFailure.tooLarge,
      ),
      DriveUploadFailure.pageLoad ||
      DriveUploadFailure.readyTimeout ||
      DriveUploadFailure.idleTimeout ||
      DriveUploadFailure.rendererGone => const DriveNotSaved(
        DriveSaveFailure.driveUnreachable,
      ),
      DriveUploadFailure.driveFull => const DriveNotSaved(
        DriveSaveFailure.driveFull,
      ),
      DriveUploadFailure.rejected => const DriveNotSaved(
        DriveSaveFailure.rejected,
      ),
    };
  }

  void _log(String cause) => Logs().w('DriveUploadSourceImpl::upload: $cause');
}
