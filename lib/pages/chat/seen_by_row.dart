import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message_time_style.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

enum MessageStatus { sending, sent, hasBeenSeen, error }

class SeenByRow extends StatelessWidget {
  final List<User> getSeenByUsers;
  final EventStatus? eventStatus;
  final bool timelineOverlayMessage;

  final double size;

  const SeenByRow({
    this.eventStatus,
    super.key,
    required this.getSeenByUsers,
    required this.timelineOverlayMessage,
    this.size = MessageTimeStyle.seenByRowIconSize,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return getEventIcon(
      context,
      colorScheme,
      getSeenByUsers,
      eventStatus: eventStatus,
    );
  }

  MessageStatus getMessageStatus(
    List<User> seenByUsers, {
    EventStatus? eventStatus,
  }) {
    if (eventStatus == EventStatus.error) {
      return MessageStatus.error;
    }

    if (eventStatus == null || eventStatus == EventStatus.sending) {
      return MessageStatus.sending;
    }

    return seenByUsers.isEmpty ? MessageStatus.sent : MessageStatus.hasBeenSeen;
  }

  Widget getEventIcon(
    BuildContext context,
    ColorScheme colorScheme,
    List<User> seenByUsers, {
    EventStatus? eventStatus,
  }) {
    final Color secondaryColor = MessageTimeStyle.seenByRowIconSecondaryColor(
      timelineOverlayMessage,
      colorScheme,
    );
    final l10n = L10n.of(context)!;
    final (IconData icon, Color color, String label) = switch (getMessageStatus(
      seenByUsers,
      eventStatus: eventStatus,
    )) {
      MessageStatus.sending => (
        Icons.schedule,
        secondaryColor,
        l10n.messageSending,
      ),
      MessageStatus.sent => (Icons.done, secondaryColor, l10n.messageSent),
      MessageStatus.hasBeenSeen => (
        Icons.done_all,
        MessageTimeStyle.seenByRowIconPrimaryColor(timelineOverlayMessage),
        l10n.messageRead,
      ),
      MessageStatus.error => (
        Icons.error,
        colorScheme.error,
        l10n.messageFailedToSend,
      ),
    };
    return Icon(icon, color: color, size: size, semanticLabel: label);
  }
}
