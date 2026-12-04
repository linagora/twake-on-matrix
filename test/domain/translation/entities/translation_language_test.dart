import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';

void main() {
  group('ofWireName', () {
    test('aKnownWebName_givesItsLanguage', () {
      expect(
        TranslationLanguage.ofWireName('translate-russian'),
        TranslationLanguage.russian,
      );
    });

    for (final name in <Object?>['translate-german', 42, null]) {
      test('anUnknownName_${name}_givesNothing', () {
        expect(TranslationLanguage.ofWireName(name), isNull);
      });
    }

    test('everyLanguage_readsBackFromItsWireName', () {
      for (final language in TranslationLanguage.values) {
        expect(TranslationLanguage.ofWireName(language.wireName), language);
      }
    });
  });

  group('forLanguageCode', () {
    test('aKnownCode_givesItsLanguage', () {
      expect(
        TranslationLanguage.forLanguageCode('vi'),
        TranslationLanguage.vietnamese,
      );
    });

    test('anUnknownCode_fallsBackToEnglish', () {
      expect(
        TranslationLanguage.forLanguageCode('de'),
        TranslationLanguage.english,
      );
    });
  });
}
