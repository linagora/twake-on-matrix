import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';

part 'drive_save_batch.freezed.dart';

@freezed
abstract class DriveSaveBatch with _$DriveSaveBatch {
  const factory DriveSaveBatch({
    @Default({}) Map<DriveAttachmentRef, DriveSavedFile> saved,
    @Default({}) Map<DriveAttachmentRef, DriveSaveFailure> failed,
    @Default([]) List<DriveAttachmentRef> unconfirmed,
  }) = _DriveSaveBatch;
}
