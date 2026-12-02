import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class OlderChatLink extends StatelessWidget {
  final VoidCallback onOpen;

  const OlderChatLink({required this.onOpen, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              l10n.thisChatContinuesAnOlderChat,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          LinagoraButton(
            variant: LinagoraButtonVariant.text,
            label: l10n.seeOlderMessages,
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}
