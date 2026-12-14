import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/pages/saved_messages/open_saved_messages_state.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';

part 'open_saved_messages_controller.g.dart';

// One controller per screen, so a screen left below another one stays quiet.
enum OpenSavedMessagesFrom { chatList, newChat }

@riverpod
class OpenSavedMessagesController extends _$OpenSavedMessagesController {
  @override
  OpenSavedMessagesState build(OpenSavedMessagesFrom from) =>
      const OpenSavedMessagesState.idle();

  /// [name] is stored as the room name when the room is created.
  Future<void> open({required String name}) async {
    if (state is OpenSavedMessagesOpening) return;
    state = const OpenSavedMessagesState.opening();
    final userId = ref.read(activeUserIdProvider);
    try {
      final roomId = await ref
          .read(openSavedMessagesRoomUseCaseProvider)
          .execute(name: name);
      if (!ref.mounted) return;
      state = ref.read(activeUserIdProvider) == userId
          ? OpenSavedMessagesState.opened(roomId)
          : const OpenSavedMessagesState.idle();
    } on SavedMessagesRoomException {
      if (!ref.mounted) return;
      state = const OpenSavedMessagesState.failed();
    } finally {
      if (ref.mounted && state is OpenSavedMessagesOpening) {
        state = const OpenSavedMessagesState.failed();
      }
    }
  }
}
