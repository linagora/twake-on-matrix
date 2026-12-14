import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source.provider.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/exceptions/assistant_consent_exception.dart';
import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/assistant_request/widgets/assistant_request_card.dart';

class _FakeSource implements AssistantConsentSource {
  final consents = StreamController<AssistantConsent>();
  final saved = <({String assistantId, bool accepted})>[];
  Exception? failure;
  Completer<void>? hold;

  @override
  Stream<AssistantConsent> watchConsent({
    required String userId,
    required String roomId,
  }) => consents.stream;

  @override
  Future<void> saveAnswer({
    required String userId,
    required String roomId,
    required String assistantId,
    required bool accepted,
  }) async {
    await hold?.future;
    final error = failure;
    if (error != null) throw error;
    saved.add((assistantId: assistantId, accepted: accepted));
  }
}

void main() {
  const me = '@me:example.com';
  const roomId = '!dm:example.com';
  final request = AssistantRequest(
    assistantId: '@hermes_asker:example.com',
    requesterId: '@asker:example.com',
    at: DateTime.fromMillisecondsSinceEpoch(2000),
  );

  late _FakeSource source;

  setUp(() => source = _FakeSource());
  tearDown(() => source.consents.close());

  Future<void> pumpCard(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [assistantConsentSourceProvider.overrideWithValue(source)],
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: AssistantRequestCard(
              userId: me,
              roomId: roomId,
              displayNameOf: (_) => 'Alice',
            ),
          ),
        ),
      ),
    );
  }

  Future<void> emit(WidgetTester tester, AssistantConsent consent) async {
    source.consents.add(consent);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('shows nothing without a standing request', (tester) async {
    await pumpCard(tester);
    await emit(tester, const AssistantConsent());

    expect(find.byKey(const ValueKey('assistant_request_card')), findsNothing);
  });

  testWidgets('shows who asks with Accept and Refuse', (tester) async {
    await pumpCard(tester);
    await emit(tester, AssistantConsent(requests: [request]));

    expect(find.textContaining('Alice asks'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Refuse'), findsOneWidget);
  });

  testWidgets('Accept saves a yes for the asked assistant', (tester) async {
    await pumpCard(tester);
    await emit(tester, AssistantConsent(requests: [request]));

    await tester.tap(find.byKey(const ValueKey('assistant_request_accept')));
    await tester.pump();

    expect(source.saved, [(assistantId: request.assistantId, accepted: true)]);
  });

  testWidgets('Refuse saves a no', (tester) async {
    await pumpCard(tester);
    await emit(tester, AssistantConsent(requests: [request]));

    await tester.tap(find.byKey(const ValueKey('assistant_request_refuse')));
    await tester.pump();

    expect(source.saved, [(assistantId: request.assistantId, accepted: false)]);
  });

  testWidgets('the card goes away once the request is answered', (
    tester,
  ) async {
    await pumpCard(tester);
    await emit(tester, AssistantConsent(requests: [request]));
    await emit(
      tester,
      AssistantConsent(
        requests: [request],
        answers: [
          AssistantAnswer(
            assistantId: request.assistantId,
            userId: me,
            accepted: true,
            at: DateTime.fromMillisecondsSinceEpoch(3000),
          ),
        ],
      ),
    );

    expect(find.byKey(const ValueKey('assistant_request_card')), findsNothing);
  });

  testWidgets('the card goes away when the request is withdrawn', (
    tester,
  ) async {
    await pumpCard(tester);
    await emit(tester, AssistantConsent(requests: [request]));
    await emit(tester, const AssistantConsent());

    expect(find.byKey(const ValueKey('assistant_request_card')), findsNothing);
  });

  testWidgets(
    'a room without the right to answer shows an error, not a crash',
    (tester) async {
      source.failure = const AssistantConsentAnswerForbidden();
      await pumpCard(tester);
      await emit(tester, AssistantConsent(requests: [request]));

      await tester.tap(find.byKey(const ValueKey('assistant_request_accept')));
      await tester.pump();
      await tester.pump();

      expect(
        find.textContaining('does not let members answer'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('assistant_request_card')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('another failure shows the retry message', (tester) async {
    source.failure = const AssistantConsentAnswerFailed();
    await pumpCard(tester);
    await emit(tester, AssistantConsent(requests: [request]));

    await tester.tap(find.byKey(const ValueKey('assistant_request_refuse')));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Try again'), findsOneWidget);
  });

  testWidgets('the buttons are disabled while the answer is saved', (
    tester,
  ) async {
    source.hold = Completer<void>();
    await pumpCard(tester);
    await emit(tester, AssistantConsent(requests: [request]));

    await tester.tap(find.byKey(const ValueKey('assistant_request_accept')));
    await tester.pump();

    final accept = tester.widget<TextButton>(
      find.byKey(const ValueKey('assistant_request_accept')),
    );
    final refuse = tester.widget<TextButton>(
      find.byKey(const ValueKey('assistant_request_refuse')),
    );
    expect(accept.onPressed, isNull);
    expect(refuse.onPressed, isNull);
    source.hold!.complete();
    await tester.pump();
  });

  testWidgets('an error does not stay on the next request', (tester) async {
    source.failure = const AssistantConsentAnswerFailed();
    await pumpCard(tester);
    await emit(tester, AssistantConsent(requests: [request]));
    await tester.tap(find.byKey(const ValueKey('assistant_request_accept')));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Try again'), findsOneWidget);

    await emit(tester, const AssistantConsent());
    await emit(tester, AssistantConsent(requests: [request]));

    expect(find.textContaining('Try again'), findsNothing);
  });

  testWidgets('two requests wait one after the other', (tester) async {
    final second = AssistantRequest(
      assistantId: '@hermes_second:example.com',
      requesterId: '@second:example.com',
      at: DateTime.fromMillisecondsSinceEpoch(2500),
    );
    await pumpCard(tester);
    await emit(tester, AssistantConsent(requests: [request, second]));
    expect(find.textContaining('Alice asks'), findsOneWidget);

    await emit(
      tester,
      AssistantConsent(
        requests: [request, second],
        answers: [
          AssistantAnswer(
            assistantId: request.assistantId,
            userId: me,
            accepted: true,
            at: DateTime.fromMillisecondsSinceEpoch(3000),
          ),
        ],
      ),
    );

    expect(
      find.byKey(const ValueKey('assistant_request_card')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('assistant_request_refuse')));
    await tester.pump();
    expect(source.saved, [(assistantId: second.assistantId, accepted: false)]);
  });
}
