import 'package:freezed_annotation/freezed_annotation.dart';

part 'open_saved_messages_state.freezed.dart';

@freezed
sealed class OpenSavedMessagesState with _$OpenSavedMessagesState {
  const factory OpenSavedMessagesState.idle() = OpenSavedMessagesIdle;

  const factory OpenSavedMessagesState.opening() = OpenSavedMessagesOpening;

  const factory OpenSavedMessagesState.opened(String roomId) =
      OpenSavedMessagesOpened;

  const factory OpenSavedMessagesState.failed() = OpenSavedMessagesFailed;
}
