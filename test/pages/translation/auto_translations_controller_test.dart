import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/scribe/datasources_impl/scribe_source.provider.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_prompt.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/domain/scribe/exceptions/scribe_exception.dart';
import 'package:twake_chat/domain/scribe/sources/scribe_source.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/domain/translation/policy/auto_translate_brake.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.provider.dart';
import 'package:twake_chat/pages/translation/auto_translations_controller.dart';
import 'package:twake_chat/pages/translation/providers/auto_translate_setting_provider.dart';
import 'package:twake_chat/pages/translation/states/auto_translations_state.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';

import '../../providers/fake_active_user_id.dart';

const _eventId = r'$e';
const _englishText = 'Are you coming with us tonight or not?';
const _frenchText = 'Bonjour, est-ce que tu viens ce soir avec nous ?';
const _translatedText = 'Est-ce que tu viens avec nous ce soir ?';
const _clearRoom = ScribeRoom(
  isEncrypted: false,
  isDirect: false,
  scribeEnabled: false,
);
const _encryptedRoom = ScribeRoom(
  isEncrypted: true,
  isDirect: false,
  scribeEnabled: true,
);

class _Call {
  _Call({required this.prompt, required this.renewSession});

  final ScribePrompt prompt;
  final Future<DriveSession> Function() renewSession;
  final answer = Completer<String>();
}

class _Source implements ScribeSource {
  final calls = <_Call>[];

  @override
  Future<String> rewrite({
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
    required ScribePrompt prompt,
    required String draft,
  }) {
    final call = _Call(prompt: prompt, renewSession: renewSession);
    calls.add(call);
    return call.answer.future;
  }
}

class _Harness {
  _Harness({
    TranslationLanguage? language = TranslationLanguage.french,
    bool holdsSession = true,
  }) {
    final session = DriveSession(
      idToken: DriveIdToken(value: 'id', expiresAt: DateTime.utc(2100)),
      platformUrl: Uri.parse('https://alice.twake.example'),
    );
    container = ProviderContainer.test(
      overrides: [
        scribeSourceProvider.overrideWithValue(source),
        autoTranslateSettingProvider.overrideWith((ref) => settings.stream),
        driveSessionProvider.overrideWithBuild(
          (ref, notifier) => holdsSession ? session : null,
        ),
        followFakeActiveUserId(),
        autoTranslateClockProvider.overrideWithValue(() => now),
      ],
    );
    container.listen(autoTranslateSettingProvider, (_, _) {});
    settings.add(AutoTranslateSetting(language: language));
    states = container.listen(autoTranslationsControllerProvider, (_, _) {});
  }

  final settings = StreamController<AutoTranslateSetting>.broadcast();
  final source = _Source();
  DateTime now = DateTime.utc(2026, 12, 1, 10);
  late final ProviderContainer container;
  late final ProviderSubscription<AutoTranslationsState> states;

  AutoTranslationsController get controller =>
      container.read(autoTranslationsControllerProvider.notifier);

  AutoTranslationsState get state => states.read();

  static TranslatableMessage message(
    String eventId, {
    String text = _englishText,
  }) => TranslatableMessage(
    eventId: eventId,
    text: text,
    isOwn: false,
    kind: MessageTextKind.text,
  );

  Future<void> show(
    String eventId, {
    String text = _englishText,
    ScribeRoom room = _clearRoom,
  }) async {
    await pumpEventQueue();
    controller.onVisible(
      room: room,
      message: message(eventId, text: text),
    );
    await pumpEventQueue();
  }

  Future<void> answer(int call) async {
    source.calls[call].answer.complete(_translatedText);
    await pumpEventQueue();
  }

  Future<void> ready() => pumpEventQueue();

  Future<void> turnOff() async {
    settings.add(const AutoTranslateSetting.off());
    await pumpEventQueue();
  }

  Future<void> breakWith(int call, Error error) async {
    source.calls[call].answer.completeError(error);
    await pumpEventQueue();
  }

  Future<void> fail(int call, Exception error) async {
    source.calls[call].answer.completeError(error);
    await pumpEventQueue();
  }

  Future<void> switchAccount() async {
    container
        .read(fakeActiveUserIdProvider.notifier)
        .switchTo('@bob:example.org');
    await pumpEventQueue();
  }

  Future<void> translate(TranslatableMessage message) => container
      .read(silentTranslateMessageUseCaseProvider)
      .execute(
        room: _clearRoom,
        message: message,
        language: TranslationLanguage.french,
      );
}

class _QuietCase {
  const _QuietCase(
    this.name, {
    this.language = TranslationLanguage.french,
    this.holdsSession = true,
    this.text = _englishText,
    this.room = _clearRoom,
  });

  final String name;
  final TranslationLanguage? language;
  final bool holdsSession;
  final String text;
  final ScribeRoom room;

  static const all = [
    _QuietCase('leaves a message already in the language', text: _frenchText),
    _QuietCase('never in an encrypted room', room: _encryptedRoom),
    _QuietCase('never signs in', holdsSession: false),
    _QuietCase('setting off asks nothing', language: null),
  ];
}

class _Scenarios {
  static Future<void> asksNothing(_QuietCase quiet) async {
    final harness = _Harness(
      language: quiet.language,
      holdsSession: quiet.holdsSession,
    );

    await harness.show(_eventId, text: quiet.text, room: quiet.room);

    expect(harness.source.calls, isEmpty);
    expect(harness.state.translated, isEmpty);
  }

  static Future<void> translatesOnce() async {
    final harness = _Harness();

    await harness.show(_eventId);
    await harness.show(_eventId);
    expect(harness.source.calls, hasLength(1));
    expect(harness.source.calls.single.prompt, ScribePrompt.translateFrench);

    await harness.answer(0);
    await harness.show(_eventId);

    expect(harness.source.calls, hasLength(1));
    expect(
      harness.state.shownFor(_eventId, _englishText)?.text,
      _translatedText,
    );
  }

  static Future<void> oneAtATime() async {
    final harness = _Harness();

    await harness.show(r'$a');
    await harness.show(r'$b');
    expect(harness.source.calls, hasLength(1));

    await harness.answer(0);
    expect(harness.source.calls, hasLength(2));

    await harness.answer(1);
    expect(harness.state.translated.keys, [r'$a', r'$b']);
  }

  static Future<void> dropsAnswerOfPreviousAccount() async {
    final harness = _Harness();

    await harness.show(_eventId);
    await harness.switchAccount();
    await harness.answer(0);

    expect(harness.state.translated, isEmpty);

    await harness.show(_eventId);
    expect(harness.source.calls, hasLength(2));
  }

  static Future<void> newAccountDoesNotWaitForPrevious() async {
    final harness = _Harness();

    await harness.show(_eventId);
    await harness.switchAccount();
    await harness.show(_eventId);

    expect(harness.source.calls, hasLength(2));
  }

  static Future<void> pausesAfterRateLimit() async {
    final harness = _Harness();

    await harness.show(r'$a');
    await harness.fail(0, const DriveRateLimited());
    await harness.show(r'$b');
    expect(harness.source.calls, hasLength(1));

    harness.now = harness.now.add(AutoTranslateBrake.window);
    await harness.show(r'$b');
    await harness.show(r'$c');

    expect(harness.source.calls, hasLength(2));
  }

  static Future<void> failureKeepsQueueGoing() async {
    final harness = _Harness();

    await harness.show(r'$a');
    await harness.show(r'$b');
    await harness.fail(0, const ScribeRewriteFailed());
    expect(harness.source.calls, hasLength(2));

    await harness.answer(1);
    expect(harness.state.translated.keys, [r'$b']);
  }

  static Future<void> waitingMessageDroppedWhenTurnedOff() async {
    final harness = _Harness();
    await harness.ready();

    await harness.show(r'$a');
    await harness.show(r'$b');
    await harness.turnOff();
    await harness.answer(0);

    expect(harness.source.calls, hasLength(1));
  }

  static Future<void> waitingMessageDroppedOncePaused() async {
    final harness = _Harness();
    await harness.ready();

    await harness.show(r'$a');
    await harness.show(r'$b');
    await harness.fail(0, const DriveRateLimited());

    expect(harness.source.calls, hasLength(1));
  }

  static Future<void> errorKeepsQueueGoing() async {
    final reported = <Object>[];
    await runZonedGuarded(() async {
      final harness = _Harness();
      await harness.ready();

      await harness.show(r'$a');
      await harness.show(r'$b');
      await harness.breakWith(0, StateError('bad answer'));
      await harness.answer(1);

      expect(harness.state.translated.keys, [r'$b']);
    }, (error, _) => reported.add(error));

    expect(reported, [isA<StateError>()]);
  }

  static Future<void> keptOriginalStaysOriginal() async {
    final harness = _Harness();
    await harness.show(_eventId);
    await harness.answer(0);

    harness.controller.keepOriginal(_eventId);
    await harness.show(_eventId);

    expect(harness.state.shownFor(_eventId, _englishText), isNull);
    expect(harness.source.calls, hasLength(1));
  }

  static Future<void> editShowsNewOriginal() async {
    final harness = _Harness();
    await harness.show(_eventId);
    await harness.answer(0);

    expect(harness.state.shownFor(_eventId, 'edited text'), isNull);
  }

  static Future<void> keepsAtMost500Results() async {
    final harness = _Harness();

    for (var index = 0; index <= 500; index++) {
      await harness.show('\$m$index');
      await harness.answer(index);
      harness.now = harness.now.add(const Duration(seconds: 4));
    }

    expect(harness.state.translated, hasLength(500));
    expect(harness.state.translated.containsKey(r'$m0'), isFalse);
    expect(harness.state.translated.containsKey(r'$m500'), isTrue);
  }

  static Future<void> silentRefusesWithoutHeldSession() async {
    final harness = _Harness(holdsSession: false);

    await expectLater(
      harness.translate(_Harness.message(_eventId)),
      throwsA(isA<TranslationSignInRequired>()),
    );
    expect(harness.source.calls, isEmpty);
  }

  static Future<void> silentNeverRenews() async {
    final harness = _Harness();
    final translating = harness.translate(_Harness.message(_eventId));
    await pumpEventQueue();

    await expectLater(
      harness.source.calls.single.renewSession(),
      throwsA(isA<TranslationSignInRequired>()),
    );

    await harness.answer(0);
    await expectLater(translating, completes);
  }
}

void main() {
  for (final quiet in _QuietCase.all) {
    test(quiet.name, () => _Scenarios.asksNothing(quiet));
  }
  test('translates a foreign message once', _Scenarios.translatesOnce);
  test('one request at a time', _Scenarios.oneAtATime);
  test(
    'an answer for the previous account is dropped',
    _Scenarios.dropsAnswerOfPreviousAccount,
  );
  test(
    'the next account does not wait for an answer of the previous one',
    _Scenarios.newAccountDoesNotWaitForPrevious,
  );
  test('a 429 pauses the next messages', _Scenarios.pausesAfterRateLimit);
  test(
    'a failure does not stop the next messages',
    _Scenarios.failureKeepsQueueGoing,
  );
  test(
    'a waiting message is dropped when the setting is turned off',
    _Scenarios.waitingMessageDroppedWhenTurnedOff,
  );
  test(
    'a waiting message is dropped once a 429 pauses',
    _Scenarios.waitingMessageDroppedOncePaused,
  );
  test(
    'an Error does not stop the queue and is reported',
    _Scenarios.errorKeepsQueueGoing,
  );
  test('kept original stays original', _Scenarios.keptOriginalStaysOriginal);
  test('an edit shows the new original', _Scenarios.editShowsNewOriginal);
  test(
    'keeps at most 500 results, the oldest dropped',
    _Scenarios.keepsAtMost500Results,
  );
  test(
    'the silent use case refuses without a held session',
    _Scenarios.silentRefusesWithoutHeldSession,
  );
  test(
    'the silent use case never renews a refused token',
    _Scenarios.silentNeverRenews,
  );
}
