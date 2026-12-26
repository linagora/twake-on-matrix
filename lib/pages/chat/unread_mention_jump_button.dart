import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_floating_button_badge.dart';
import 'package:twake_chat/pages/chat/unread_mention_jump_controller.dart';

class UnreadMentionJumpButton extends ConsumerWidget {
  const UnreadMentionJumpButton({
    super.key,
    required this.roomId,
    required this.unreadMentionEventIds,
    required this.onJump,
  });

  final String roomId;
  final List<String> unreadMentionEventIds;
  final Future<bool> Function(String eventId) onJump;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (unreadMentionEventIds.isEmpty) return const SizedBox.shrink();
    final provider = unreadMentionJumpControllerProvider(roomId);
    ref.watch(provider);
    return ChatFloatingButtonBadge(
      count: unreadMentionEventIds.length,
      countLabel: L10n.of(
        context,
      )!.unreadMentionsCount(unreadMentionEventIds.length),
      child: FloatingActionButton(
        heroTag: null,
        onPressed: () => _jumpToNext(context, ref.read(provider.notifier)),
        mini: true,
        tooltip: L10n.of(context)!.jumpToUnreadMention,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        child: const Icon(Icons.alternate_email),
      ),
    );
  }

  Future<void> _jumpToNext(
    BuildContext context,
    UnreadMentionJumpController controller,
  ) async {
    final eventId = controller.nextMentionId(unreadMentionEventIds);
    if (eventId == null) return;
    final landed = await onJump(eventId);
    if (landed && context.mounted) controller.markJumped(eventId);
  }
}
