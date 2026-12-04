import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/sources/auto_translate_setting_source.dart';
import 'package:twake_chat/domain/translation/usecases/save_auto_translate_setting_usecase.dart';

class _Source implements AutoTranslateSettingSource {
  final saves = <AutoTranslateSetting>[];

  @override
  Stream<AutoTranslateSetting> watch() => const Stream.empty();

  @override
  Future<void> save(AutoTranslateSetting setting) async => saves.add(setting);
}

void main() {
  test('saves the setting through the source', () async {
    final source = _Source();

    await SaveAutoTranslateSettingUseCase(
      source,
    ).execute(const AutoTranslateSetting(language: TranslationLanguage.french));

    expect(source.saves, [
      const AutoTranslateSetting(language: TranslationLanguage.french),
    ]);
  });
}
