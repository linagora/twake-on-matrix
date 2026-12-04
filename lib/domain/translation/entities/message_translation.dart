import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';

part 'message_translation.freezed.dart';

@freezed
abstract class MessageTranslation with _$MessageTranslation {
  const factory MessageTranslation({
    required String eventId,
    required String sourceText,
    required TranslationLanguage language,
    required String text,
  }) = _MessageTranslation;
}
