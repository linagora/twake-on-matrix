import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/pages/chat/events/message_content_style.dart';
import 'package:twake_chat/pages/chat/events/message_time_style.dart';
import 'package:twake_chat/pages/chat/events/text_message_retry_button.dart';
import 'package:twake_chat/pages/chat/seen_by_row.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/room_status_extension.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:matrix/matrix.dart';

class MessageTime extends StatelessWidget {
  const MessageTime({
    super.key,
    required this.event,
    required this.showSeenIcon,
    required this.timeline,
    required this.timelineOverlayMessage,
    required this.room,
    this.onRetryTextMessage,
  });

  final Event event;
  final bool showSeenIcon;
  final bool timelineOverlayMessage;
  final Timeline timeline;
  final Room room;
  final Future<void> Function(Event)? onRetryTextMessage;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    // A photo may have any colour: in high contrast the time sits on a plain
    // surface, in the colours of a bubble.
    final isOnMedia =
        timelineOverlayMessage && !MediaQuery.highContrastOf(context);
    return Container(
      padding: timelineOverlayMessage
          ? const EdgeInsets.symmetric(vertical: 4, horizontal: 8)
          : null,
      decoration: timelineOverlayMessage
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: isOnMedia
                  ? colorScheme.scrim.withValues(alpha: 0.16)
                  : colorScheme.surfaceContainer,
            )
          : null,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (event.isPinned) ...[
            Semantics(
              container: true,
              child: TwakeIconButton(
                tooltip: L10n.of(context)!.pin,
                icon: Icons.push_pin_outlined,
                size: MessageStyle.pushpinIconSize,
                paddingAll: MessageStyle.paddingAllPushpin,
                margin: EdgeInsets.zero,
                iconColor: isOnMedia
                    ? MessageContentStyle.onMediaColor
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 4.0),
          ],
          if (!event.redacted &&
              event.hasAggregatedEvents(timeline, RelationshipTypes.edit))
            Text(
              '${L10n.of(context)!.edited} ',
              textScaler: const TextScaler.linear(1.0),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isOnMedia
                    ? MessageContentStyle.onMediaColor
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          Text(
            DateFormat("HH:mm").format(event.originServerTs),
            textScaler: const TextScaler.linear(1.0),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: isOnMedia
                  ? MessageContentStyle.onMediaColor
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          TextMessageRetryButton(
            event: event.latestVersion(timeline),
            onRetry: onRetryTextMessage,
          ),
          if (showSeenIcon) ...[
            SizedBox(width: MessageTimeStyle.paddingTimeAndIcon),
            SeenByRow(
              timelineOverlayMessage: isOnMedia,
              getSeenByUsers: room.getSeenByUsers(
                timeline,
                eventId: event.eventId,
              ),
              eventStatus: event.status,
            ),
          ],
        ],
      ),
    );
  }
}
