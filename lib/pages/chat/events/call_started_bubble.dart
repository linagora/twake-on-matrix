import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/call_bubble.dart';

class CallStartedBubble extends StatelessWidget {
  const CallStartedBubble({
    super.key,
    required this.title,
    required this.isOwn,
    required this.isVideo,
    required this.isOngoing,
    required this.sentAt,
    required this.isAlignedToEnd,
    required this.onJoin,
  });

  final String title;
  final bool isOwn;
  final bool isVideo;
  final bool isOngoing;
  final DateTime sentAt;
  final bool isAlignedToEnd;
  final VoidCallback? onJoin;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final twakeColors = TwakeUiColors.of(context);
    return CallBubble(
      isOwnMessage: isOwn,
      isAlignedToEnd: isAlignedToEnd,
      isVideo: isVideo,
      title: title,
      statusIcon: isOwn ? Icons.call_made : Icons.call_received,
      status: isOngoing ? l10n.callLineOngoing : l10n.callLineEnded,
      statusColor: isOngoing
          ? twakeColors.success.main
          : Theme.of(context).colorScheme.onSurfaceVariant,
      sentAt: sentAt,
      action: isOngoing && onJoin != null
          ? LinagoraButton(
              key: const Key('call-started-join'),
              label: l10n.callLineJoin,
              size: LinagoraButtonSize.xs,
              backgroundColor: twakeColors.success.main,
              foregroundColor: twakeColors.success.contrastText,
              onPressed: onJoin,
            )
          : null,
    );
  }
}
