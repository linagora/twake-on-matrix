import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/translation/entities/message_translation.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';

part 'message_translation_state.freezed.dart';

@freezed
sealed class MessageTranslationState with _$MessageTranslationState {
  const MessageTranslationState._();

  const factory MessageTranslationState.translating({
    required String sourceText,
    required TranslationLanguage language,
    required int ticket,
  }) = MessageTranslating;

  const factory MessageTranslationState.translated(
    MessageTranslation translation,
  ) = MessageTranslated;

  bool appliesTo(String shownText) => switch (this) {
    MessageTranslating(:final sourceText) => sourceText == shownText,
    MessageTranslated(:final translation) =>
      translation.sourceText == shownText,
  };
}
