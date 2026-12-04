import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/forward/usecases/forward_messages_usecase.provider.dart';
import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/pages/forward/forward_state.dart';

part 'forward_controller.g.dart';

@riverpod
class ForwardController extends _$ForwardController {
  @override
  ForwardState build() => const ForwardState.idle();

  /// A non-null [savedMessagesRoomName] adds the saved messages room, created
  /// with that name on first use.
  Future<void> forward({
    required List<Map<String, Object?>> messages,
    required List<String> roomIds,
    String? savedMessagesRoomName,
  }) async {
    if (state is ForwardSending) return;
    if (messages.isEmpty ||
        (roomIds.isEmpty && savedMessagesRoomName == null)) {
      return;
    }
    state = const ForwardState.sending();
    try {
      final targets = [...roomIds];
      var failedTargets = 0;
      if (savedMessagesRoomName != null) {
        try {
          final savedRoomId = await ref
              .read(openSavedMessagesRoomUseCaseProvider)
              .execute(name: savedMessagesRoomName);
          if (!targets.contains(savedRoomId)) targets.add(savedRoomId);
        } on SavedMessagesRoomException {
          failedTargets++;
        }
        if (!ref.mounted) return;
      }
      final result = await ref
          .read(forwardMessagesUseCaseProvider)
          .execute(messages: messages, roomIds: targets);
      if (!ref.mounted) return;
      state = ForwardState.done(
        successCount: result.successCount,
        partialCount: result.partialCount,
        totalCount: result.totalCount + failedTargets,
        roomIds: targets,
      );
    } finally {
      if (ref.mounted && state is ForwardSending) {
        state = const ForwardState.idle();
      }
    }
  }
}
