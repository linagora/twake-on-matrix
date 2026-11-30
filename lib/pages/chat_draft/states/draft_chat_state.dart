import 'package:freezed_annotation/freezed_annotation.dart';

part 'draft_chat_state.freezed.dart';

@freezed
abstract class DraftChatState with _$DraftChatState {
  const factory DraftChatState({
    @Default(false) bool isSending,
    @Default(false) bool isEmojiPickerVisible,
  }) = _DraftChatState;
}
