import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/translation/models/auto_translate_content.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';

void main() {
  const content = AutoTranslateContent();

  group('read', () {
    test('enabledWithAKnownPrompt_isOnInThatLanguage', () {
      expect(
        content.read({'enabled': true, 'prompt': 'translate-french'}),
        const AutoTranslateSetting(language: TranslationLanguage.french),
      );
    });

    test('disabledWithAPrompt_isOff', () {
      expect(
        content.read({'enabled': false, 'prompt': 'translate-french'}),
        const AutoTranslateSetting.off(),
      );
    });

    test('enabledWithAnUnknownPrompt_isOff', () {
      expect(
        content.read({'enabled': true, 'prompt': 'translate-german'}),
        const AutoTranslateSetting.off(),
      );
    });

    for (final malformed in <Object?>[
      {'enabled': 'yes'},
      'x',
      null,
    ]) {
      test('malformed_${malformed}_isOff', () {
        expect(content.read(malformed), const AutoTranslateSetting.off());
      });
    }
  });

  group('write', () {
    test('on_givesTheWebShapeWithThePrompt', () {
      expect(
        content.write(
          const AutoTranslateSetting(language: TranslationLanguage.vietnamese),
        ),
        {'enabled': true, 'prompt': 'translate-vietnamese'},
      );
    });

    test('off_givesOnlyDisabled', () {
      expect(content.write(const AutoTranslateSetting.off()), {
        'enabled': false,
      });
    });
  });

  test('off_isNotOn', () {
    expect(const AutoTranslateSetting.off().isOn, isFalse);
    expect(
      const AutoTranslateSetting(language: TranslationLanguage.english).isOn,
      isTrue,
    );
  });
}
