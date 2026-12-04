import 'package:twake_chat/domain/scribe/entities/scribe_prompt.dart';

enum TranslationLanguage {
  french(ScribePrompt.translateFrench),

  english(ScribePrompt.translateEnglish),

  russian(ScribePrompt.translateRussian),

  vietnamese(ScribePrompt.translateVietnamese);

  const TranslationLanguage(this.prompt);

  final ScribePrompt prompt;
}
