import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_prompt.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/domain/scribe/exceptions/scribe_exception.dart';
import 'package:twake_chat/domain/scribe/sources/scribe_source.dart';
import 'package:twake_chat/domain/scribe/usecases/rewrite_draft_usecase.dart';
import 'package:twake_chat/domain/translation/entities/message_translation.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.provider.dart';
import 'package:twake_chat/pages/translation/message_translation_controller.dart';
import 'package:twake_chat/pages/translation/states/message_translation_state.dart';

const _roomId = '!room:example.com';
const _eventId = r'$e';
const _room = ScribeRoom(
  isEncrypted: false,
  isDirect: false,
  scribeEnabled: false,
);
const _message = TranslatableMessage(
  eventId: _eventId,
  text: 'Hola',
  isOwn: false,
  kind: MessageTextKind.text,
);

class _Source implements ScribeSource {
  final _answers = <ScribePrompt, Completer<String>>{};

  Completer<String> answerTo(TranslationLanguage language) =>
      _answers.putIfAbsent(language.prompt, Completer.new);

  @override
  Future<String> rewrite({
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
    required ScribePrompt prompt,
    required String draft,
  }) => _answers.putIfAbsent(prompt, Completer.new).future;
}

void main() {
  final session = DriveSession(
    idToken: DriveIdToken(value: 'id', expiresAt: DateTime.utc(2100)),
    platformUrl: Uri.parse('https://alice.twake.example'),
  );
  late _Source source;
  late ProviderContainer container;
  late ProviderSubscription<Map<String, MessageTranslationState>> translations;

  setUp(() {
    source = _Source();
    container = ProviderContainer.test(
      overrides: [
        translateMessageUseCaseProvider.overrideWithValue(
          TranslateMessageUseCase(
            rewrite: RewriteDraftUseCase(
              source: source,
              obtainSession: () async => session,
              renewSession: () async => session,
              currentAccount: () => '@alice:example.com',
            ),
          ),
        ),
      ],
    );
    translations = container.listen(
      messageTranslationControllerProvider(_roomId),
      (_, _) {},
    );
  });

  MessageTranslationController controller() =>
      container.read(messageTranslationControllerProvider(_roomId).notifier);

  Future<void> translate(TranslationLanguage language) => controller()
      .translate(room: _room, message: _message, language: language);

  test('shows translating, then the translation', () async {
    final result = translate(TranslationLanguage.english);
    expect(translations.read()[_eventId], isA<MessageTranslating>());

    source.answerTo(TranslationLanguage.english).complete('Hello');
    await result;

    final state = translations.read()[_eventId];
    expect(state, isA<MessageTranslated>());
    expect((state! as MessageTranslated).translation.text, 'Hello');
  });

  test('a failure goes back to the original and rethrows', () async {
    final result = translate(TranslationLanguage.english);
    source
        .answerTo(TranslationLanguage.english)
        .completeError(const ScribeRewriteFailed());

    await expectLater(result, throwsA(isA<ScribeRewriteFailed>()));
    expect(translations.read().containsKey(_eventId), isFalse);
  });

  test(
    'a failure of a pick that a later pick replaced is not reported',
    () async {
      final french = translate(TranslationLanguage.french);
      final english = translate(TranslationLanguage.english);
      source.answerTo(TranslationLanguage.english).complete('Hello');
      await english;

      source
          .answerTo(TranslationLanguage.french)
          .completeError(const ScribeRewriteFailed());

      await expectLater(french, completes);
      final state = translations.read()[_eventId];
      expect((state! as MessageTranslated).translation.text, 'Hello');
    },
  );

  test('a failure after show original is not reported', () async {
    final result = translate(TranslationLanguage.english);
    controller().showOriginal(_eventId);

    source
        .answerTo(TranslationLanguage.english)
        .completeError(const ScribeRewriteFailed());

    await expectLater(result, completes);
    expect(translations.read().containsKey(_eventId), isFalse);
  });

  test('show original wins over a late answer', () async {
    final result = translate(TranslationLanguage.english);
    controller().showOriginal(_eventId);

    source.answerTo(TranslationLanguage.english).complete('Hello');
    await result;

    expect(translations.read().containsKey(_eventId), isFalse);
  });

  test('a later pick wins over an earlier answer', () async {
    final french = translate(TranslationLanguage.french);
    final english = translate(TranslationLanguage.english);

    source.answerTo(TranslationLanguage.english).complete('Hello');
    await english;
    source.answerTo(TranslationLanguage.french).complete('Bonjour');
    await french;

    final state = translations.read()[_eventId];
    expect(state, isA<MessageTranslated>());
    final translation = (state! as MessageTranslated).translation;
    expect(translation.language, TranslationLanguage.english);
    expect(translation.text, 'Hello');
  });

  test(
    'an earlier answer arriving first is dropped while a later pick runs',
    () async {
      final french = translate(TranslationLanguage.french);
      final english = translate(TranslationLanguage.english);

      source.answerTo(TranslationLanguage.french).complete('Bonjour');
      await french;

      expect(translations.read()[_eventId], isA<MessageTranslating>());

      source.answerTo(TranslationLanguage.english).complete('Hello');
      await english;

      final state = translations.read()[_eventId];
      final translation = (state! as MessageTranslated).translation;
      expect(translation.language, TranslationLanguage.english);
      expect(translation.text, 'Hello');
    },
  );

  test('an answer after dispose touches nothing', () async {
    final result = translate(TranslationLanguage.english);
    translations.close();
    await container.pump();

    source.answerTo(TranslationLanguage.english).complete('Hello');

    await expectLater(result, completes);
  });

  test('appliesTo follows the shown text', () {
    const state = MessageTranslationState.translated(
      MessageTranslation(
        eventId: _eventId,
        sourceText: 'Hola',
        language: TranslationLanguage.english,
        text: 'Hello',
      ),
    );

    expect(state.appliesTo('Hola'), isTrue);
    expect(state.appliesTo('Hola!'), isFalse);
  });
}
