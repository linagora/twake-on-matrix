import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/find_direct_chat_exception.dart';
import 'package:twake_chat/domain/direct_chat/usecases/find_direct_chat_usecase.provider.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat_state.dart';

part 'new_private_chat_controller.g.dart';

@riverpod
class NewPrivateChatController extends _$NewPrivateChatController {
  @override
  NewPrivateChatState build() => const NewPrivateChatState.idle();

  /// Ends in `room` or `draft`, which the screen navigates to, or `failed`;
  /// ignored while a lookup is running.
  Future<void> openContact({
    required String matrixId,
    String? displayName,
  }) async {
    if (_isBusy) return;
    state = const NewPrivateChatState.opening();
    try {
      final roomId = await ref
          .read(findDirectChatUseCaseProvider)
          .execute(contactMxId: matrixId);
      if (!ref.mounted) return;
      state = roomId == null
          ? NewPrivateChatState.draft(
              matrixId: matrixId,
              displayName: displayName,
            )
          : NewPrivateChatState.room(roomId);
    } on FindDirectChatException catch (error) {
      if (!ref.mounted) return;
      state = NewPrivateChatState.failed(error);
    } finally {
      if (ref.mounted && state is NewPrivateChatOpening) {
        state = const NewPrivateChatState.idle();
      }
    }
  }

  /// [name] is stored as the room name when the room is created.
  Future<void> openSavedMessages({required String name}) async {
    if (_isBusy) return;
    state = const NewPrivateChatState.openingSavedMessages();
    try {
      final roomId = await ref
          .read(openSavedMessagesRoomUseCaseProvider)
          .execute(name: name);
      if (!ref.mounted) return;
      state = NewPrivateChatState.room(roomId);
    } on SavedMessagesRoomException {
      if (!ref.mounted) return;
      state = const NewPrivateChatState.savedMessagesFailed();
    } finally {
      if (ref.mounted && state is NewPrivateChatOpeningSavedMessages) {
        state = const NewPrivateChatState.savedMessagesFailed();
      }
    }
  }

  bool get _isBusy =>
      state is NewPrivateChatOpening ||
      state is NewPrivateChatOpeningSavedMessages;
}
