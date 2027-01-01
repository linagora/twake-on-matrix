import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';

part 'drive_save_state.freezed.dart';

@freezed
sealed class DriveSaveState with _$DriveSaveState {
  const factory DriveSaveState.saving() = DriveSaveInProgress;

  const factory DriveSaveState.saved(DriveSavedFile file) = DriveSaveSucceeded;

  const factory DriveSaveState.notSaved(DriveSaveFailure failure) =
      DriveSaveFailed;

  const factory DriveSaveState.unconfirmed() = DriveSaveUnconfirmed;
}
