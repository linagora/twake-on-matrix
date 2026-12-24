import 'package:twake_chat/domain/drive/entities/drive_attachment_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/drive/sources/drive_attachment_source.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';
import 'package:twake_chat/domain/drive/sources/drive_upload_source.dart';

class SaveAttachmentToDriveUseCase {
  const SaveAttachmentToDriveUseCase({
    required DriveAttachmentSource attachments,
    required DriveFileIntentSource intents,
    required DriveUploadSource uploads,
  }) : _attachments = attachments,
       _intents = intents,
       _uploads = uploads;

  static const fetchIdleLimit = Duration(seconds: 60);

  static const releaseLimit = Duration(seconds: 10);

  final DriveAttachmentSource _attachments;
  final DriveFileIntentSource _intents;
  final DriveUploadSource _uploads;

  Future<DriveSaveOutcome> execute(
    DriveAttachmentRef attachment, {
    required DriveRun run,
    required void Function() onReleaseFailed,
  }) async {
    final cancellation = run.cancellation;
    final DriveAttachmentFile file;
    try {
      file = await _attachments.fetchToLocalFile(
        attachment,
        cancellation: cancellation,
        idleLimit: fetchIdleLimit,
      );
    } on DriveAttachmentTooLarge {
      return const DriveNotSaved(DriveSaveFailure.tooLarge);
    } on Exception {
      return cancellation.isCancelled
          ? const DriveSaveCancelled()
          : const DriveNotSaved(DriveSaveFailure.attachmentUnavailable);
    }
    try {
      return await _send(file, run);
    } finally {
      await _release(file, onReleaseFailed);
    }
  }

  Future<DriveSaveOutcome> _send(DriveAttachmentFile file, DriveRun run) async {
    final DriveIntent intent;
    try {
      intent = await run.openIntent(_intents, DriveFileIntentAction.upload);
    } on Exception catch (error) {
      return _unsentOutcomeOf(error);
    }
    return _uploads.upload(
      file,
      intent: intent,
      cancellation: run.cancellation,
    );
  }

  DriveSaveOutcome _unsentOutcomeOf(Exception error) => switch (error) {
    DriveException() => _outcomeOfDriveError(error),
    DriveSaveException() => _outcomeOfSaveError(error),
    _ => const DriveNotSaved(DriveSaveFailure.driveUnreachable),
  };

  DriveSaveOutcome _outcomeOfDriveError(DriveException error) =>
      switch (error) {
        DriveSignInCancelled() => const DriveSaveCancelled(),
        DriveSessionSuperseded() => const DriveSaveCancelled(),
        DriveNotConfigured() => const DriveNotSaved(
          DriveSaveFailure.serviceMissing,
        ),
        DriveSignInFailed() ||
        DriveWorkplaceUnknown() ||
        DriveExchangeRejected() ||
        DriveChatAppMissing() ||
        DriveIntentFailed() ||
        DriveRateLimited() ||
        DriveTimedOut() ||
        DriveOffline() => const DriveNotSaved(
          DriveSaveFailure.driveUnreachable,
        ),
      };

  DriveSaveOutcome _outcomeOfSaveError(DriveSaveException error) =>
      switch (error) {
        DriveRunCancelled() => const DriveSaveCancelled(),
        DriveServiceMissing() => const DriveNotSaved(
          DriveSaveFailure.serviceMissing,
        ),
        DriveAttachmentUnavailable() => const DriveNotSaved(
          DriveSaveFailure.attachmentUnavailable,
        ),
        DriveAttachmentTooLarge() => const DriveNotSaved(
          DriveSaveFailure.tooLarge,
        ),
      };

  Future<void> _release(
    DriveAttachmentFile file,
    void Function() onReleaseFailed,
  ) async {
    try {
      await _attachments.release(file).timeout(releaseLimit);
    } on Exception {
      onReleaseFailed();
    }
  }
}
