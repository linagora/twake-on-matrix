import 'package:twake_chat/domain/drive/entities/drive_attachment_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';

abstract interface class DriveUploadSource {
  Future<DriveSaveOutcome> upload(
    DriveAttachmentFile file, {
    required DriveIntent intent,
    required DriveRunCancellation cancellation,
  });
}
