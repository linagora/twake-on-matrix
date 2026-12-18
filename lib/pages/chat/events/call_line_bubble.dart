import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/model/call/call_line.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/call_bubble.dart';
import 'package:twake_chat/presentation/extensions/call_line_extension.dart';

/// A call as one bubble of the chat, with nothing to act on (DECISION.md D31).
class CallLineBubble extends StatelessWidget {
  const CallLineBubble({
    super.key,
    required this.line,
    required this.sentAt,
    required this.isAlignedToEnd,
  });

  final CallLine line;
  final DateTime sentAt;
  final bool isAlignedToEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final twakeColors = TwakeUiColors.of(context);
    return CallBubble(
      isOwnMessage: line.isOutgoing,
      isAlignedToEnd: isAlignedToEnd,
      isVideo: line.isVideo,
      title: line.title(l10n),
      statusIcon: _arrowOf(line),
      status: line.status(l10n),
      statusColor: line.outcome == CallLineOutcome.answered
          ? twakeColors.success.main
          : twakeColors.error.main,
      sentAt: sentAt,
    );
  }

  static IconData _arrowOf(CallLine line) {
    if (line.isOutgoing) return Icons.call_made;
    return line.outcome == CallLineOutcome.answered
        ? Icons.call_received
        : Icons.call_missed;
  }
}
