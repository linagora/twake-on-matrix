import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_assistant_answer_source.provider.dart';
import 'package:twake_chat/domain/assistant/entities/assistant_question.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_answer_source.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/assistant/providers/assistant_question_providers.dart';
import 'package:twake_chat/pages/assistant/providers/my_assistant_user_id_provider.dart';
import 'package:twake_chat/pages/assistant/widgets/assistant_question_answers.dart';

const _me = '@me:example.com';
const _assistant = '@assistant:example.com';

class _Source implements AssistantAnswerSource {
  final sent = <String>[];
  final gates = <Completer<void>>[];

  @override
  Future<({Future<void> sent})> send({
    required String roomId,
    required String text,
    required String transactionId,
  }) async {
    sent.add(text);
    final gate = Completer<void>();
    gates.add(gate);
    return (sent: gate.future);
  }
}

void main() {
  final start = DateTime.utc(2026, 12, 8, 10);
  final question = QuestionMessage(
    eventId: r'$q1',
    senderId: _assistant,
    sentAt: start,
    isSent: true,
    isInThread: false,
    mark: QuestionMark.asked(
      id: 'q1',
      expiresAt: start.add(const Duration(minutes: 5)),
    ),
  );
  final reply = QuestionMessage(
    eventId: r'$reply',
    senderId: _me,
    sentAt: start,
    isSent: true,
    isInThread: false,
    mark: const QuestionMark.none(),
  );

  late _Source source;
  late DateTime now;
  late List<QuestionMessage> messages;

  setUp(() {
    source = _Source();
    now = start;
    messages = [question];
  });

  Future<void> pumpAnswers(
    WidgetTester tester, {
    Future<String?> Function()? assistant,
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          myAssistantUserIdProvider(_me).overrideWith(
            (ref) => assistant?.call() ?? Future.value(_assistant),
          ),
          assistantAnswerSourceProvider(_me).overrideWithValue(source),
          assistantClockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: AssistantQuestionAnswers(
              userId: _me,
              roomId: '!room:example.com',
              askerId: _assistant,
              eventId: r'$q1',
              readMessages: () => messages,
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder button(String label) => find.widgetWithText(LinagoraButton, label);

  bool isEnabled(WidgetTester tester, String label) =>
      tester.widget<LinagoraButton>(button(label)).onPressed != null;

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(button(label));
    await tester.pump();
  }

  Future<void> fail(WidgetTester tester) async {
    source.gates.last.completeError(const AssistantAnswerNotSent());
    await tester.pump();
  }

  testWidgets('shows Yes and No under the open question', (tester) async {
    await pumpAnswers(tester);

    expect(button('Yes'), findsOneWidget);
    expect(button('No'), findsOneWidget);
    expect(button('Tap to retry'), findsNothing);
  });

  for (final (name, assistant) in <(String, Future<String?> Function())>[
    ('someone else', () async => '@else:example.com'),
    ('an account without assistant', () async => null),
    ('a failed lookup', () async => throw const AssistantUnavailable()),
  ]) {
    testWidgets('shows nothing for $name', (tester) async {
      await pumpAnswers(tester, assistant: assistant);

      expect(find.byType(LinagoraButton), findsNothing);
    });
  }

  testWidgets('does not look the assistant up for a closed question', (
    tester,
  ) async {
    var lookups = 0;
    messages = [reply, question];

    await pumpAnswers(
      tester,
      assistant: () async {
        lookups++;
        return _assistant;
      },
    );

    expect(find.byType(LinagoraButton), findsNothing);
    expect(lookups, 0);
  });

  testWidgets('shows nothing under an older question', (tester) async {
    messages = [question.copyWith(eventId: r'$newer'), question];

    await pumpAnswers(tester);

    expect(find.byType(LinagoraButton), findsNothing);
  });

  testWidgets('removes the buttons when the question expires', (tester) async {
    await pumpAnswers(tester);

    now = start.add(const Duration(minutes: 5));
    await tester.pump(const Duration(minutes: 5));
    await tester.pump();

    expect(find.byType(LinagoraButton), findsNothing);
  });

  testWidgets('a tap after a late timer sends nothing', (tester) async {
    await pumpAnswers(tester);

    now = start.add(const Duration(minutes: 5));
    await tap(tester, 'Yes');
    await tester.pump();

    expect(source.sent, isEmpty);
    expect(find.byType(LinagoraButton), findsNothing);
  });

  testWidgets('disables both buttons while the answer goes', (tester) async {
    await pumpAnswers(tester);

    await tap(tester, 'Yes');

    expect(source.sent, ['yes']);
    expect(isEnabled(tester, 'Yes'), isFalse);
    expect(isEnabled(tester, 'No'), isFalse);
  });

  testWidgets('offers a retry that sends the same answer', (tester) async {
    await pumpAnswers(tester);
    await tap(tester, 'No');
    await fail(tester);

    expect(isEnabled(tester, 'Yes'), isFalse);
    expect(isEnabled(tester, 'No'), isFalse);
    await tap(tester, 'Tap to retry');

    expect(source.sent, ['no', 'no']);
    expect(button('Tap to retry'), findsNothing);
  });

  testWidgets('does not retry once the user has answered otherwise', (
    tester,
  ) async {
    await pumpAnswers(tester);
    await tap(tester, 'Yes');
    await fail(tester);

    messages = [reply, question];
    await tap(tester, 'Tap to retry');

    expect(source.sent, ['yes']);
  });

  testWidgets('answers in French when the app is in French', (tester) async {
    await pumpAnswers(tester, locale: const Locale('fr'));

    await tap(tester, 'Non');

    expect(source.sent, ['non']);
  });

  testWidgets('answers in English in any other language', (tester) async {
    await pumpAnswers(tester, locale: const Locale('de'));

    final l10n = await L10n.delegate.load(const Locale('de'));
    await tap(tester, l10n.yes);

    expect(source.sent, ['yes']);
  });
}
