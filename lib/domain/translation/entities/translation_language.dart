import 'package:twake_chat/domain/scribe/entities/scribe_prompt.dart';

enum TranslationLanguage {
  french(ScribePrompt.translateFrench, 'translate-french', 'fr'),

  english(ScribePrompt.translateEnglish, 'translate-english', 'en'),

  russian(ScribePrompt.translateRussian, 'translate-russian', 'ru'),

  vietnamese(ScribePrompt.translateVietnamese, 'translate-vietnamese', 'vi');

  const TranslationLanguage(this.prompt, this.wireName, this.languageCode);

  final ScribePrompt prompt;

  final String wireName;

  final String languageCode;

  static TranslationLanguage? ofWireName(Object? name) {
    for (final language in values) {
      if (language.wireName == name) return language;
    }
    return null;
  }

  static TranslationLanguage forLanguageCode(String code) {
    for (final language in values) {
      if (language.languageCode == code) return language;
    }
    return english;
  }
}
