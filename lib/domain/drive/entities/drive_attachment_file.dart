import 'package:freezed_annotation/freezed_annotation.dart';

part 'drive_attachment_file.freezed.dart';

@freezed
abstract class DriveAttachmentFile with _$DriveAttachmentFile {
  const factory DriveAttachmentFile({
    required String path,
    required String name,
    required String mimeType,
  }) = _DriveAttachmentFile;
}
