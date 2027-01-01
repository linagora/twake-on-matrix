import 'package:freezed_annotation/freezed_annotation.dart';

part 'drive_save_outcome.freezed.dart';

@freezed
abstract class DriveSavedFile with _$DriveSavedFile {
  const factory DriveSavedFile({required String fileId, required String name}) =
      _DriveSavedFile;
}

enum DriveSaveFailure {
  attachmentUnavailable,
  tooLarge,
  driveUnreachable,
  serviceMissing,
  driveFull,
  rejected,
}

sealed class DriveSaveOutcome {
  const DriveSaveOutcome();
}

final class DriveSaved extends DriveSaveOutcome {
  const DriveSaved(this.file);

  final DriveSavedFile file;
}

final class DriveNotSaved extends DriveSaveOutcome {
  const DriveNotSaved(this.failure);

  final DriveSaveFailure failure;
}

final class DriveSaveCancelled extends DriveSaveOutcome {
  const DriveSaveCancelled();
}

final class DriveSaveUnknown extends DriveSaveOutcome {
  const DriveSaveUnknown();
}
