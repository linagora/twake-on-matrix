import 'package:twake_chat/domain/drive/entities/drive_attachment_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';

abstract interface class DriveAttachmentSource {
  Future<DriveAttachmentFile> fetchToLocalFile(
    DriveAttachmentRef attachment, {
    required DriveRunCancellation cancellation,
    required Duration idleLimit,
  });

  Future<void> release(DriveAttachmentFile file);
}
