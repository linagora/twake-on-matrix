import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/utils/date_time_extension.dart';

class ScheduledMessageRow extends StatelessWidget {
  const ScheduledMessageRow({
    super.key,
    required this.message,
    this.onLongPress,
  });

  final ScheduledMessage message;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Material(
        color: LinagoraRefColors.material().primary[95],
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    message.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyLarge,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  message.sendAt.toLocal().localizedTimeOfDay(context),
                  style: textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
