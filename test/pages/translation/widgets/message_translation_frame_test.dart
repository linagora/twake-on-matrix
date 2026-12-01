import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_prompt.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/domain/scribe/sources/scribe_source.dart';
import 'package:twake_chat/domain/scribe/usecases/rewrite_draft_usecase.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/message_translation_controller.dart';
import 'package:twake_chat/pages/translation/widgets/message_translation_frame.dart';

const _roomId = '!room:example.com';
const _eventId = r'$e';
const _originalKey = ValueKey('original_message');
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
  late final answer = Completer<String>();

  @override
  Future<String> rewrite({
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
    required ScribePrompt prompt,
    required String draft,
  }) => answer.future;
}

void main() {
  final session = DriveSession(
    idToken: DriveIdToken(value: 'id', expiresAt: DateTime.utc(2100)),
    platformUrl: Uri.parse('https://alice.twake.example'),
  );
  late _Source source;
  late ProviderContainer container;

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
  });

  Future<void> pumpFrame(
    WidgetTester tester, {
    TranslatableMessage message = _message,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: MessageTranslationFrame(
              roomId: _roomId,
              message: message,
              original: const Text('Hola', key: _originalKey),
              timestamp: const Text('10:42'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  void startTranslation() {
    unawaited(
      container
          .read(messageTranslationControllerProvider(_roomId).notifier)
          .translate(
            room: _room,
            message: _message,
            language: TranslationLanguage.english,
          ),
    );
  }

  testWidgets('without a translation it shows the original', (tester) async {
    await pumpFrame(tester);

    expect(find.byKey(_originalKey), findsOneWidget);
    expect(find.text('Translating…'), findsNothing);
    expect(find.byKey(const ValueKey('translated_message_text')), findsNothing);
  });

  testWidgets('while translating it shows the original and Translating…', (
    tester,
  ) async {
    await pumpFrame(tester);
    startTranslation();
    await tester.pump();

    expect(find.byKey(_originalKey), findsOneWidget);
    expect(find.text('Translating…'), findsOneWidget);
  });

  testWidgets('a translation replaces the original in italics', (tester) async {
    await pumpFrame(tester);
    startTranslation();
    source.answer.complete('Hello');
    await tester.pumpAndSettle();

    final text = tester.widget<Text>(
      find.byKey(const ValueKey('translated_message_text')),
    );
    expect(text.data, 'Hello');
    expect(text.style?.fontStyle, FontStyle.italic);
    expect(find.byKey(_originalKey), findsNothing);
    expect(find.text('10:42'), findsOneWidget);
  });

  testWidgets('an edited message shows its new original, not the old '
      'translation', (tester) async {
    await pumpFrame(tester);
    startTranslation();
    source.answer.complete('Hello');
    await tester.pumpAndSettle();

    await pumpFrame(tester, message: _message.copyWith(text: 'Hola editado'));

    expect(find.byKey(_originalKey), findsOneWidget);
    expect(find.byKey(const ValueKey('translated_message_text')), findsNothing);
    expect(find.text('Translating…'), findsNothing);
  });

  testWidgets('Show original goes back to the original', (tester) async {
    await pumpFrame(tester);
    startTranslation();
    source.answer.complete('Hello');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('show_original_message')));
    await tester.pumpAndSettle();

    expect(find.byKey(_originalKey), findsOneWidget);
    expect(find.byKey(const ValueKey('translated_message_text')), findsNothing);
  });
}
