import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/usecases/save_auto_translate_setting_usecase.provider.dart';
import 'package:twake_chat/pages/translation/providers/auto_translate_setting_provider.dart';

part 'auto_translate_setting_controller.g.dart';

typedef AutoTranslateSettingWanted = ({
  AutoTranslateSetting setting,
  bool saving,
});

@riverpod
class AutoTranslateSettingController extends _$AutoTranslateSettingController {
  @override
  AutoTranslateSettingWanted? build() {
    ref.listen<AutoTranslateSetting?>(
      autoTranslateSettingProvider.select((setting) => setting.value),
      (_, stored) {
        final wanted = state;
        if (stored == null || wanted == null) return;
        if (stored == wanted.setting || !wanted.saving) state = null;
      },
    );
    return null;
  }

  Future<void> turnOn({required String languageCode}) => _save(
    AutoTranslateSetting(
      language: TranslationLanguage.forLanguageCode(languageCode),
    ),
  );

  Future<void> turnOff() => _save(const AutoTranslateSetting.off());

  Future<void> choose(TranslationLanguage language) =>
      _save(AutoTranslateSetting(language: language));

  Future<void> _save(AutoTranslateSetting setting) async {
    state = (setting: setting, saving: true);
    try {
      await ref.read(saveAutoTranslateSettingUseCaseProvider).execute(setting);
      if (ref.mounted && state != null) {
        state = (setting: setting, saving: false);
      }
    } on Exception {
      if (ref.mounted) state = null;
      rethrow;
    }
  }
}
