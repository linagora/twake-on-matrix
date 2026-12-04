import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/domain/scribe/usecases/rewrite_draft_usecase.dart';
import 'package:twake_chat/domain/translation/entities/message_translation.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';

class TranslateMessageUseCase {
  const TranslateMessageUseCase({required RewriteDraftUseCase rewrite})
    : _rewrite = rewrite;

  final RewriteDraftUseCase _rewrite;

  Future<MessageTranslation> execute({
    required ScribeRoom room,
    required TranslatableMessage message,
    required TranslationLanguage language,
  }) async {
    if (!message.isTranslatable) throw const TranslationNotAllowed();
    final text = await _rewrite.execute(
      room: room,
      prompt: language.prompt,
      draft: message.text,
    );
    return MessageTranslation(
      eventId: message.eventId,
      sourceText: message.text,
      language: language,
      text: text,
    );
  }
}
