import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/translation/entities/message_translation.dart';

part 'auto_translations_state.freezed.dart';

@freezed
abstract class AutoTranslationsState with _$AutoTranslationsState {
  const AutoTranslationsState._();

  const factory AutoTranslationsState({
    @Default({}) Map<String, MessageTranslation> translated,
    @Default({}) Set<String> keptOriginal,
  }) = _AutoTranslationsState;

  MessageTranslation? shownFor(String eventId, String shownText) {
    if (keptOriginal.contains(eventId)) return null;
    final translation = translated[eventId];
    return translation?.sourceText == shownText ? translation : null;
  }
}
