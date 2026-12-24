import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

class ChatDetailsGroupDescriptionView extends StatelessWidget {
  const ChatDetailsGroupDescriptionView({
    super.key,
    required this.topic,
    this.above,
  });

  final String topic;
  final Widget? above;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    final description = topic.trim();
    final displayText = description.isEmpty ? l10n.noDescription : description;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?above,
        Container(
          width: double.infinity,
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.description,
                style: textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                displayText,
                style: textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
