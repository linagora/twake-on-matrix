import 'package:freezed_annotation/freezed_annotation.dart';

part 'edit_contact_state.freezed.dart';

@freezed
sealed class EditContactState with _$EditContactState {
  const factory EditContactState.editing() = EditContactEditing;

  const factory EditContactState.saving() = EditContactSaving;

  const factory EditContactState.failed(Exception error) = EditContactFailed;
}
