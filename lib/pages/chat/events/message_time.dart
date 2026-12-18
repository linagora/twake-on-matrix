import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/pages/chat/events/message_time_style.dart';
import 'package:twake_chat/pages/chat/events/text_message_retry_button.dart';
import 'package:twake_chat/pages/chat/seen_by_row.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/room_status_extension.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:linagora_design_flutter/colors/linagora_ref_colors.dart';
import 'package:linagora_design_flutter/colors/linagora_state_layer.dart';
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
    return Container(
      padding: timelineOverlayMessage
          ? const EdgeInsets.symmetric(vertical: 4, horizontal: 8)
          : null,
      decoration: timelineOverlayMessage
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: LinagoraStateLayer(Colors.black).opacityLayer3,
            )
          : null,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (event.isPinned) ...[
            TwakeIconButton(
              tooltip: L10n.of(context)!.pin,
              icon: Icons.push_pin_outlined,
              size: MessageStyle.pushpinIconSize,
              paddingAll: MessageStyle.paddingAllPushpin,
              margin: EdgeInsets.zero,
              tapTargetSize: TwakeTapTargetSize.shrinkWrap,
              iconColor: timelineOverlayMessage
                  ? Colors.white
                  : LinagoraRefColors.material().neutral[50],
            ),
            const SizedBox(width: 4.0),
          ],
          if (!event.redacted &&
              event.hasAggregatedEvents(timeline, RelationshipTypes.edit))
            Text(
              '${L10n.of(context)!.edited} ',
              textScaler: const TextScaler.linear(1.0),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: timelineOverlayMessage
                    ? Colors.white
                    : LinagoraRefColors.material().tertiary[30],
              ),
            ),
          Text(
            DateFormat(
              "HH:mm",
            ).format(event.getDisplayEvent(timeline).originServerTs),
            textScaler: const TextScaler.linear(1.0),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: timelineOverlayMessage
                  ? Colors.white
                  : LinagoraRefColors.material().tertiary[30],
            ),
          ),
          TextMessageRetryButton(
            event: event.latestVersion(timeline),
            onRetry: onRetryTextMessage,
          ),
          if (showSeenIcon) ...[
            SizedBox(width: MessageTimeStyle.paddingTimeAndIcon),
            SeenByRow(
              timelineOverlayMessage: timelineOverlayMessage,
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
