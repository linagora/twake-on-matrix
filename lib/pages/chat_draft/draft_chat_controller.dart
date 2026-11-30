import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/pages/chat_draft/states/draft_chat_state.dart';

part 'draft_chat_controller.g.dart';

@riverpod
class DraftChatController extends _$DraftChatController {
  @override
  DraftChatState build(String contactMxId) => const DraftChatState();

  void startSending() => state = state.copyWith(isSending: true);

  void stopSending() => state = state.copyWith(isSending: false);

  void showEmojiPicker() => state = state.copyWith(isEmojiPickerVisible: true);

  void hideEmojiPicker() => state = state.copyWith(isEmojiPickerVisible: false);
}
