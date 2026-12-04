import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class TranslationLanguageLabel {
  const TranslationLanguageLabel();

  String of(L10n l10n, TranslationLanguage language) => switch (language) {
    TranslationLanguage.french => l10n.scribeTranslateFrench,
    TranslationLanguage.english => l10n.scribeTranslateEnglish,
    TranslationLanguage.russian => l10n.scribeTranslateRussian,
    TranslationLanguage.vietnamese => l10n.scribeTranslateVietnamese,
  };
}
