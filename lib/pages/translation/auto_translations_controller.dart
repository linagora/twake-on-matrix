import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/domain/translation/entities/message_translation.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/policy/auto_translate_brake.dart';
import 'package:twake_chat/domain/translation/policy/language_guess.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.provider.dart';
import 'package:twake_chat/pages/translation/providers/auto_translate_setting_provider.dart';
import 'package:twake_chat/pages/translation/states/auto_translations_state.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';

part 'auto_translations_controller.g.dart';

@Riverpod(keepAlive: true)
DateTime Function() autoTranslateClock(Ref ref) => DateTime.now;

@Riverpod(keepAlive: true)
class AutoTranslationsController extends _$AutoTranslationsController {
  static const resultsCap = 500;

  late _Turn _turn;
  late Future<void> _queue;

  @override
  AutoTranslationsState build() {
    ref.watch(activeUserIdProvider);
    _turn = _Turn(
      AutoTranslateBrake(now: ref.watch(autoTranslateClockProvider)),
    );
    _queue = Future<void>.value();
    return const AutoTranslationsState();
  }

  void onVisible({
    required ScribeRoom room,
    required TranslatableMessage message,
  }) {
    final language = _languageToAsk(room, message);
    if (language == null) return;
    final turn = _turn;
    final job = _queue.then(
      (_) => _translate(turn, room: room, message: message, language: language),
    );
    _queue = job.then<void>((_) {}, onError: Zone.current.handleUncaughtError);
  }

  void keepOriginal(String eventId) {
    final current = state;
    state = current.copyWith(keptOriginal: {...current.keptOriginal, eventId});
  }

  TranslationLanguage? _languageToAsk(
    ScribeRoom room,
    TranslatableMessage message,
  ) {
    final language = ref.read(autoTranslateSettingProvider).value?.language;
    if (language == null || !_mayAsk(room, message)) return null;
    if (const LanguageGuess().isLikelyIn(message.text, language) != false) {
      return null;
    }
    return _turn.brake.admit(message.eventId) ? language : null;
  }

  bool _mayAsk(ScribeRoom room, TranslatableMessage message) =>
      room.offersScribe &&
      !room.isEncrypted &&
      message.isTranslatable &&
      ref.read(driveSessionProvider) != null &&
      !state.keptOriginal.contains(message.eventId);

  Future<void> _translate(
    _Turn turn, {
    required ScribeRoom room,
    required TranslatableMessage message,
    required TranslationLanguage language,
  }) async {
    if (_stateOf(turn) == null || !_stillWanted(turn, language)) return;
    try {
      final translation = await ref
          .read(silentTranslateMessageUseCaseProvider)
          .execute(room: room, message: message, language: language);
      _store(turn, translation);
    } on DriveRateLimited {
      turn.brake.pause();
    } on Exception {
      return;
    }
  }

  bool _stillWanted(_Turn turn, TranslationLanguage language) =>
      !turn.brake.isPaused &&
      ref.read(autoTranslateSettingProvider).value?.language == language;

  void _store(_Turn turn, MessageTranslation translation) {
    final current = _stateOf(turn);
    if (current == null) return;
    final translated = {...current.translated}
      ..remove(translation.eventId)
      ..[translation.eventId] = translation;
    while (translated.length > resultsCap) {
      translated.remove(translated.keys.first);
    }
    state = current.copyWith(translated: translated);
  }

  AutoTranslationsState? _stateOf(_Turn turn) {
    if (!ref.mounted) return null;
    final current = state;
    return identical(turn, _turn) ? current : null;
  }
}

final class _Turn {
  _Turn(this.brake);

  final AutoTranslateBrake brake;
}
