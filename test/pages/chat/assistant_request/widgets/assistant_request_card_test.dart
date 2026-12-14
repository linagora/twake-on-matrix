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

const _me = '@me:example.com';
const _cardKey = ValueKey('assistant_request_card');
const _acceptKey = ValueKey('assistant_request_accept');
const _refuseKey = ValueKey('assistant_request_refuse');

typedef _Saved = ({String assistantId, bool accepted});

class _FakeSource implements AssistantConsentSource {
  final consents = StreamController<AssistantConsent>();
  final saved = <_Saved>[];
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

class _Harness {
  _Harness(this.tester);

  final WidgetTester tester;
  final source = _FakeSource();

  Future<void> pump() => tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [assistantConsentSourceProvider.overrideWithValue(source)],
      child: MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: AssistantRequestCard(
            userId: _me,
            roomId: '!dm:example.com',
            displayNameOf: (_) => 'Alice',
          ),
        ),
      ),
    ),
  );

  Future<void> emit(AssistantConsent consent) async {
    source.consents.add(consent);
    await tester.pump();
    await tester.pump();
  }

  Future<void> tap(ValueKey<String> key) async {
    await tester.tap(find.byKey(key));
    await tester.pump();
    await tester.pump();
  }

  Future<void> close() => source.consents.close();
}

AssistantRequest _request({
  String assistantId = '@hermes_asker:example.com',
  String requesterId = '@asker:example.com',
  int at = 2000,
}) => AssistantRequest(
  assistantId: assistantId,
  requesterId: requesterId,
  at: DateTime.fromMillisecondsSinceEpoch(at),
);

AssistantAnswer _answerTo(AssistantRequest request) => AssistantAnswer(
  assistantId: request.assistantId,
  userId: _me,
  accepted: true,
  at: DateTime.fromMillisecondsSinceEpoch(3000),
);

void _test(
  String name,
  Future<void> Function(_Harness harness) body, {
  Exception? failure,
}) {
  testWidgets(name, (tester) async {
    final harness = _Harness(tester)..source.failure = failure;
    addTearDown(harness.close);
    await harness.pump();
    await body(harness);
  });
}

void main() {
  _showingTests();
  _answeringTests();
  _failureTests();
}

void _showingTests() {
  final request = _request();

  group('showing the request', () {
    _test('shows nothing without a standing request', (harness) async {
      await harness.emit(const AssistantConsent());

      expect(find.byKey(_cardKey), findsNothing);
    });

    _test('shows who asks with Accept and Refuse', (harness) async {
      await harness.emit(AssistantConsent(requests: [request]));

      expect(find.textContaining('Alice asks'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Refuse'), findsOneWidget);
    });

    _test('the card goes away once the request is answered', (harness) async {
      await harness.emit(AssistantConsent(requests: [request]));
      await harness.emit(
        AssistantConsent(requests: [request], answers: [_answerTo(request)]),
      );

      expect(find.byKey(_cardKey), findsNothing);
    });

    _test('the card goes away when the request is withdrawn', (harness) async {
      await harness.emit(AssistantConsent(requests: [request]));
      await harness.emit(const AssistantConsent());

      expect(find.byKey(_cardKey), findsNothing);
    });

    _test('two requests wait one after the other', (harness) async {
      final second = _request(
        assistantId: '@hermes_second:example.com',
        requesterId: '@second:example.com',
        at: 2500,
      );
      await harness.emit(AssistantConsent(requests: [request, second]));
      await harness.emit(
        AssistantConsent(
          requests: [request, second],
          answers: [_answerTo(request)],
        ),
      );
      await harness.tap(_refuseKey);

      expect(harness.source.saved, [
        (assistantId: second.assistantId, accepted: false),
      ]);
    });
  });
}

void _answeringTests() {
  final request = _request();

  group('answering', () {
    _test('Accept saves a yes for the asked assistant', (harness) async {
      await harness.emit(AssistantConsent(requests: [request]));
      await harness.tap(_acceptKey);

      expect(harness.source.saved, [
        (assistantId: request.assistantId, accepted: true),
      ]);
    });

    _test('Refuse saves a no', (harness) async {
      await harness.emit(AssistantConsent(requests: [request]));
      await harness.tap(_refuseKey);

      expect(harness.source.saved, [
        (assistantId: request.assistantId, accepted: false),
      ]);
    });

    _test('the buttons are disabled while the answer is saved', (
      harness,
    ) async {
      harness.source.hold = Completer<void>();
      await harness.emit(AssistantConsent(requests: [request]));
      await harness.tap(_acceptKey);

      final tester = harness.tester;
      expect(
        tester.widget<TextButton>(find.byKey(_acceptKey)).onPressed,
        isNull,
      );
      expect(
        tester.widget<TextButton>(find.byKey(_refuseKey)).onPressed,
        isNull,
      );
      harness.source.hold!.complete();
      await tester.pump();
    });
  });
}

void _failureTests() {
  final request = _request();

  group('failing to answer', () {
    _test('a room without the right to answer shows an error, not a crash', (
      harness,
    ) async {
      await harness.emit(AssistantConsent(requests: [request]));
      await harness.tap(_acceptKey);

      expect(
        find.textContaining('does not let members answer'),
        findsOneWidget,
      );
      expect(find.byKey(_cardKey), findsOneWidget);
      expect(harness.tester.takeException(), isNull);
    }, failure: const AssistantConsentAnswerForbidden());

    _test('another failure shows the retry message', (harness) async {
      await harness.emit(AssistantConsent(requests: [request]));
      await harness.tap(_refuseKey);

      expect(find.textContaining('Try again'), findsOneWidget);
    }, failure: const AssistantConsentAnswerFailed());

    _test('an error does not stay on the next request', (harness) async {
      await harness.emit(AssistantConsent(requests: [request]));
      await harness.tap(_acceptKey);
      expect(find.textContaining('Try again'), findsOneWidget);

      await harness.emit(const AssistantConsent());
      await harness.emit(AssistantConsent(requests: [request]));

      expect(find.textContaining('Try again'), findsNothing);
    }, failure: const AssistantConsentAnswerFailed());
  });
}
