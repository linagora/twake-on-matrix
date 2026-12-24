import 'package:freezed_annotation/freezed_annotation.dart';

part 'drive_attachment_ref.freezed.dart';

@freezed
abstract class DriveAttachmentRef with _$DriveAttachmentRef {
  const factory DriveAttachmentRef({
    required String roomId,
    required String eventId,
  }) = _DriveAttachmentRef;
}
