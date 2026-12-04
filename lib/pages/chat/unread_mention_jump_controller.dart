import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/unread_mention/policy/unread_mention_policy.provider.dart';
import 'package:twake_chat/pages/chat/unread_mention_jump_state.dart';

part 'unread_mention_jump_controller.g.dart';

@riverpod
class UnreadMentionJumpController extends _$UnreadMentionJumpController {
  @override
  UnreadMentionJumpState build(String roomId) => const UnreadMentionJumpState();

  String? nextMentionId(List<String> unreadMentionEventIds) => ref
      .read(unreadMentionPolicyProvider)
      .nextMentionId(
        unreadMentionEventIds,
        lastJumpedEventId: state.lastJumpedEventId,
      );

  void markJumped(String eventId) {
    if (!ref.mounted) return;
    state = state.copyWith(lastJumpedEventId: eventId);
  }
}
