import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';

part 'drive_save_batch.freezed.dart';

@freezed
abstract class DriveSaveBatch with _$DriveSaveBatch {
  const DriveSaveBatch._();

  const factory DriveSaveBatch({
    @Default({}) Map<DriveAttachmentRef, DriveSavedFile> saved,
    @Default({}) Map<DriveAttachmentRef, DriveSaveFailure> failed,
    @Default([]) List<DriveAttachmentRef> unconfirmed,
  }) = _DriveSaveBatch;

  Set<DriveAttachmentRef> get _attachments => {
    ...saved.keys,
    ...failed.keys,
    ...unconfirmed,
  };

  DriveSaveBatch followedBy(DriveSaveBatch later) {
    final retold = later._attachments;
    return DriveSaveBatch(
      saved: {
        for (final entry in saved.entries)
          if (!retold.contains(entry.key)) entry.key: entry.value,
        ...later.saved,
      },
      failed: {
        for (final entry in failed.entries)
          if (!retold.contains(entry.key)) entry.key: entry.value,
        ...later.failed,
      },
      unconfirmed: [
        ...unconfirmed.where((attachment) => !retold.contains(attachment)),
        ...later.unconfirmed,
      ],
    );
  }
}
