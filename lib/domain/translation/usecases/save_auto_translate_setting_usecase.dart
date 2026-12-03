import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/sources/auto_translate_setting_source.dart';

class SaveAutoTranslateSettingUseCase {
  const SaveAutoTranslateSettingUseCase(this._source);

  final AutoTranslateSettingSource _source;

  Future<void> execute(AutoTranslateSetting setting) => _source.save(setting);
}
