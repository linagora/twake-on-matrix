import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';

class CallBubble extends StatelessWidget {
  const CallBubble({
    super.key,
    required this.isOwnMessage,
    required this.isAlignedToEnd,
    required this.isVideo,
    required this.title,
    required this.statusIcon,
    required this.status,
    required this.statusColor,
    required this.sentAt,
    this.action,
  });

  final bool isOwnMessage;
  final bool isAlignedToEnd;
  final bool isVideo;
  final String title;
  final IconData statusIcon;
  final String status;
  final Color statusColor;
  final DateTime sentAt;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(
      context,
    ).extension<LinagoraTextThemeExtension>()!;
    final colorScheme = Theme.of(context).colorScheme;
    final action = this.action;
    return MessageBubble(
      isOwnMessage: isOwnMessage,
      color: MessageStyle.bubbleColor(context, isOwnMessage),
      shadows: MessageStyle.bubbleShadows(context),
      isAlignedToEnd: isAlignedToEnd,
      padding: const EdgeInsets.all(LinagoraSpacing.base * 1.5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isVideo ? Icons.videocam : Icons.call,
            color: colorScheme.primary,
          ),
          const SizedBox(width: LinagoraSpacing.base * 1.5),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: textTheme.bodyMedium4.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(statusIcon, size: 16, color: statusColor),
                    const SizedBox(width: LinagoraSpacing.base * 0.5),
                    Text(
                      status,
                      style: textTheme.bodyMedium3.copyWith(color: statusColor),
                    ),
                    const SizedBox(width: LinagoraSpacing.base),
                    Text(
                      DateFormat('HH:mm').format(sentAt),
                      style: textTheme.bodyMedium3.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: LinagoraSpacing.base * 1.5),
            action,
          ],
        ],
      ),
    );
  }
}
