import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';

class AutoTranslateContent {
  const AutoTranslateContent();

  static const type = 'app.twake.chat.auto_translate';

  AutoTranslateSetting read(Object? content) {
    if (content is! Map || content['enabled'] != true) {
      return const AutoTranslateSetting.off();
    }
    return AutoTranslateSetting(
      language: TranslationLanguage.ofWireName(content['prompt']),
    );
  }

  Map<String, Object> write(AutoTranslateSetting setting) =>
      switch (setting.language) {
        null => {'enabled': false},
        final language => {'enabled': true, 'prompt': language.wireName},
      };
}
