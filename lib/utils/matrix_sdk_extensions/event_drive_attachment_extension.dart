import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';

extension EventDriveAttachmentExtension on Event {
  DriveAttachmentRef get driveAttachment =>
      DriveAttachmentRef(roomId: room.id, eventId: eventId);
}
