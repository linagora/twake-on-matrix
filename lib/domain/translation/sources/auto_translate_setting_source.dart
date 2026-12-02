import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';

abstract interface class AutoTranslateSettingSource {
  Stream<AutoTranslateSetting> watch();

  Future<void> save(AutoTranslateSetting setting);
}
