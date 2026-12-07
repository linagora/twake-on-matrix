import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class MessageNotSentReason extends StatelessWidget {
  const MessageNotSentReason({super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      L10n.of(context)!.notSentRefusedByServer,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.error,
      ),
    );
  }
}
