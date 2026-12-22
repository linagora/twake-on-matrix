import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/widgets/twake_components/unread_count_badge.dart';

class ChatFloatingButtonBadge extends StatelessWidget {
  const ChatFloatingButtonBadge({
    super.key,
    required this.count,
    required this.child,
  });

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          child,
          if (count > 0)
            Positioned(
              top: -10,
              child: Semantics(
                label: L10n.of(context)!.unreadMessagesCount(count),
                excludeSemantics: true,
                child: UnreadCountBadge(
                  count: count,
                  backgroundColor: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
