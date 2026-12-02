import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/translation/datasources_impl/auto_translate_setting_source.provider.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';

part 'auto_translate_setting_controller.g.dart';

@riverpod
class AutoTranslateSettingController extends _$AutoTranslateSettingController {
  @override
  void build() {}

  Future<void> turnOn({required String languageCode}) => _save(
    AutoTranslateSetting(
      language: TranslationLanguage.forLanguageCode(languageCode),
    ),
  );

  Future<void> turnOff() => _save(const AutoTranslateSetting.off());

  Future<void> choose(TranslationLanguage language) =>
      _save(AutoTranslateSetting(language: language));

  Future<void> _save(AutoTranslateSetting setting) =>
      ref.read(autoTranslateSettingSourceProvider).save(setting);
}
