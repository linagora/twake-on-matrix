import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ForwardedLabel extends StatelessWidget {
  const ForwardedLabel({super.key});

  static const double _iconSize = 16;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: LinagoraSpacing.base / 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: LinagoraSpacing.base / 2,
        children: [
          Icon(Icons.shortcut, size: _iconSize, color: color),
          Flexible(
            child: Text(
              L10n.of(context)!.forwardedMessage,
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
