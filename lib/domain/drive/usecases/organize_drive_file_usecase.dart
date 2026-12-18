import 'package:twake_chat/domain/drive/entities/drive_move_request.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';

class OrganizeDriveFileUseCase {
  const OrganizeDriveFileUseCase(this._intents);

  final DriveFileIntentSource _intents;

  Future<DriveOrganizeOutcome> execute(
    List<DriveSavedFile> files, {
    required DriveRun run,
    required Future<DriveOrganizeOutcome> Function(DriveMoveRequest request)
    chooseFolder,
  }) async {
    try {
      final intent = await run.openIntent(_intents, DriveFileIntentAction.move);
      final request = DriveMoveRequest(
        intent: intent,
        fileIds: [for (final file in files) file.fileId],
      );
      return await run.cancellation.guard(() => chooseFolder(request));
    } on Exception catch (error) {
      return _outcomeOf(error);
    }
  }

  DriveOrganizeOutcome _outcomeOf(Exception error) => switch (error) {
    DriveRunCancelled() ||
    DriveSessionSuperseded() ||
    DriveSignInCancelled() => const DriveOrganizeCancelled(),
    _ => DriveOrganizeFailed(error),
  };
}
