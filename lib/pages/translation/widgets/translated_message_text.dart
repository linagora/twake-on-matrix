import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class TranslatedMessageText extends StatelessWidget {
  const TranslatedMessageText({
    super.key,
    required this.text,
    required this.onShowOriginal,
    required this.timestamp,
  });

  final String text;

  final VoidCallback onShowOriginal;

  final Widget timestamp;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          key: const ValueKey('translated_message_text'),
          style: DefaultTextStyle.of(
            context,
          ).style.copyWith(fontStyle: FontStyle.italic),
        ),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              l10n.translatedByScribe,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            TextButton(
              key: const ValueKey('show_original_message'),
              onPressed: onShowOriginal,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(l10n.showOriginalMessage),
            ),
          ],
        ),
        Visibility(
          visible: false,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: timestamp,
        ),
      ],
    );
  }
}
