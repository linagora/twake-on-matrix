import 'package:flutter/material.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/translation_language_label.dart';

class TranslationLanguageSheet extends StatelessWidget {
  const TranslationLanguageSheet({super.key});

  static Future<TranslationLanguage?> show(BuildContext context) =>
      showModalBottomSheet<TranslationLanguage>(
        context: context,
        builder: (_) => const TranslationLanguageSheet(),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    const label = TranslationLanguageLabel();
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              l10n.translateMessageInto,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final language in TranslationLanguage.values)
            ListTile(
              key: ValueKey('translation_language_${language.name}'),
              title: Text(label.of(l10n, language)),
              onTap: () => Navigator.of(context).pop(language),
            ),
        ],
      ),
    );
  }
}
