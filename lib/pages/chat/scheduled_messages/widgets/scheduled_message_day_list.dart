import 'package:flutter/material.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_message_row.dart';
import 'package:twake_chat/utils/date_time_extension.dart';

class ScheduledMessageDayList extends StatelessWidget {
  const ScheduledMessageDayList({
    super.key,
    required this.messages,
    required this.isEncrypted,
    required this.today,
    this.onLongPress,
  });

  final List<ScheduledMessage> messages;
  final bool isEncrypted;
  final DateTime today;
  final void Function(ScheduledMessage message)? onLongPress;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (isEncrypted) _warning(context),
        for (final (index, message) in messages.indexed) ...[
          if (index == 0 || !_sameDay(messages[index - 1], message))
            _day(context, message),
          ScheduledMessageRow(
            message: message,
            onLongPress: onLongPress == null
                ? null
                : () => onLongPress!(message),
          ),
        ],
      ],
    );
  }

  bool _sameDay(ScheduledMessage first, ScheduledMessage second) =>
      DateUtils.isSameDay(first.sendAt.toLocal(), second.sendAt.toLocal());

  Widget _day(BuildContext context, ScheduledMessage message) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      message.sendAt.toLocal().relativeTime(context, currentTime: today),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.labelMedium,
    ),
  );

  Widget _warning(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_outlined, color: colors.onErrorContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              L10n.of(context)!.scheduledInEncryptedRoom,
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
