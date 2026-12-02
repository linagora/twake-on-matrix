import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';

part 'auto_translate_setting.freezed.dart';

@freezed
class AutoTranslateSetting with _$AutoTranslateSetting {
  const AutoTranslateSetting({this.language});

  const AutoTranslateSetting.off() : language = null;

  final TranslationLanguage? language;

  bool get isOn => language != null;
}
