import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.provider.dart';
import 'package:twake_chat/pages/translation/states/message_translation_state.dart';

part 'message_translation_controller.g.dart';

@riverpod
class MessageTranslationController extends _$MessageTranslationController {
  int _lastTicket = 0;

  @override
  Map<String, MessageTranslationState> build(String roomId) => const {};

  Future<void> translate({
    required ScribeRoom room,
    required TranslatableMessage message,
    required TranslationLanguage language,
  }) async {
    final ticket = ++_lastTicket;
    _put(
      message.eventId,
      MessageTranslationState.translating(
        sourceText: message.text,
        language: language,
        ticket: ticket,
      ),
    );
    try {
      final translation = await ref
          .read(translateMessageUseCaseProvider)
          .execute(room: room, message: message, language: language);
      if (!ref.mounted || !_holds(message.eventId, ticket)) return;
      _put(message.eventId, MessageTranslationState.translated(translation));
    } on Exception {
      if (ref.mounted && _holds(message.eventId, ticket)) {
        _remove(message.eventId);
      }
      rethrow;
    }
  }

  void showOriginal(String eventId) => _remove(eventId);

  bool _holds(String eventId, int ticket) => switch (state[eventId]) {
    MessageTranslating(ticket: final current) => current == ticket,
    MessageTranslated() || null => false,
  };

  void _put(String eventId, MessageTranslationState entry) {
    state = Map.unmodifiable({...state, eventId: entry});
  }

  void _remove(String eventId) {
    state = Map.unmodifiable({...state}..remove(eventId));
  }
}
