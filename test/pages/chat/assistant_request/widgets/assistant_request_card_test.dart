import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source.provider.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/exceptions/assistant_consent_exception.dart';
import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/assistant_request/widgets/assistant_request_card.dart';

import 'assistant_request_card_test.mocks.dart';

const _me = '@me:example.com';
const _cardKey = ValueKey('assistant_request_card');
const _acceptKey = ValueKey('assistant_request_accept');
const _refuseKey = ValueKey('assistant_request_refuse');

typedef _Saved = ({String assistantId, bool accepted});

@GenerateNiceMocks([MockSpec<AssistantConsentSource>()])
class _SourceStub {
  _SourceStub() {
    when(
      mock.watchConsent(userId: anyNamed('userId'), roomId: anyNamed('roomId')),
    ).thenAnswer((_) => consents.stream);
    when(
      mock.saveAnswer(
        userId: anyNamed('userId'),
        roomId: anyNamed('roomId'),
        assistantId: anyNamed('assistantId'),
        accepted: anyNamed('accepted'),
      ),
    ).thenAnswer(_save);
  }

  final mock = MockAssistantConsentSource();
  final consents = StreamController<AssistantConsent>();
  final saved = <_Saved>[];
  Exception? failure;
  Completer<void>? hold;

  Future<void> _save(Invocation call) async {
    await hold?.future;
    final error = failure;
    if (error != null) throw error;
    saved.add((
      assistantId: call.namedArguments[#assistantId] as String,
      accepted: call.namedArguments[#accepted] as bool,
    ));
  }
}

class _Harness {
  _Harness(this.tester);

  final WidgetTester tester;
  final source = _SourceStub();

  Future<void> pump() => tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        assistantConsentSourceProvider.overrideWithValue(source.mock),
      ],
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

  Future<void> askAndTap(AssistantRequest request, ValueKey<String> key) async {
    await emit(AssistantConsent(requests: [request]));
    await tap(key);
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
  _test('loads the stored consent of the room before watching it', (
    harness,
  ) async {
    await harness.tester.pump();
    verifyInOrder([
      harness.source.mock.loadStoredConsent(
        userId: _me,
        roomId: '!dm:example.com',
      ),
      harness.source.mock.watchConsent(userId: _me, roomId: '!dm:example.com'),
    ]);
  });
  _showingTests();
  _answeringTests();
  _failureTests();
}

void _showingTests() {
  final request = _request();

  group('showing the request', () {
    _test('shows nothing while the consent is still loading', (harness) async {
      await harness.tester.pump();

      expect(find.byKey(_cardKey), findsNothing);
      expect(harness.tester.takeException(), isNull);
    });

    _test('shows nothing when reading the consent fails', (harness) async {
      harness.source.consents.addError(const AssistantConsentRoomNotFound());
      await harness.tester.pump();
      await harness.tester.pump();

      expect(find.byKey(_cardKey), findsNothing);
      expect(harness.tester.takeException(), isNull);
    });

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

    for (final (name, after) in [
      (
        'the card goes away once the request is answered',
        AssistantConsent(requests: [request], answers: [_answerTo(request)]),
      ),
      (
        'the card goes away when the request is withdrawn',
        const AssistantConsent(),
      ),
    ]) {
      _test(name, (harness) async {
        await harness.emit(AssistantConsent(requests: [request]));
        await harness.emit(after);

        expect(find.byKey(_cardKey), findsNothing);
      });
    }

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
    for (final (name, key, accepted) in [
      ('Accept saves a yes for the asked assistant', _acceptKey, true),
      ('Refuse saves a no', _refuseKey, false),
    ]) {
      _test(name, (harness) async {
        await harness.askAndTap(request, key);

        expect(harness.source.saved, [
          (assistantId: request.assistantId, accepted: accepted),
        ]);
      });
    }

    _test('the buttons are disabled while the answer is saved', (
      harness,
    ) async {
      harness.source.hold = Completer<void>();
      await harness.askAndTap(request, _acceptKey);

      final tester = harness.tester;
      for (final key in [_acceptKey, _refuseKey]) {
        expect(
          tester.widget<LinagoraButton>(find.byKey(key)).onPressed,
          isNull,
        );
      }
      harness.source.hold!.complete();
      await tester.pump();
    });

    _test(
      'the next request has enabled buttons while the first one still saves',
      (harness) async {
        final second = _request(
          assistantId: '@hermes_second:example.com',
          requesterId: '@second:example.com',
          at: 2500,
        );
        harness.source.hold = Completer<void>();
        await harness.emit(AssistantConsent(requests: [request, second]));
        await harness.tap(_acceptKey);

        await harness.emit(AssistantConsent(requests: [second]));

        final tester = harness.tester;
        for (final key in [_acceptKey, _refuseKey]) {
          expect(
            tester.widget<LinagoraButton>(find.byKey(key)).onPressed,
            isNotNull,
          );
        }
        harness.source.hold!.complete();
        await tester.pump();
      },
    );
  });
}

void _failureTests() {
  final request = _request();

  group('failing to answer', () {
    for (final (name, failure, message) in [
      (
        'a room without the right to answer shows an error, not a crash',
        const AssistantConsentAnswerForbidden(),
        'does not let members answer',
      ),
      (
        'another failure shows the retry message',
        const AssistantConsentAnswerFailed(),
        'Try again',
      ),
    ]) {
      _test(name, (harness) async {
        await harness.askAndTap(request, _acceptKey);

        expect(find.textContaining(message), findsOneWidget);
        expect(find.byKey(_cardKey), findsOneWidget);
        expect(harness.tester.takeException(), isNull);
      }, failure: failure);
    }

    _test(
      'an error does not move to the next request when the first one leaves',
      (harness) async {
        final second = _request(
          assistantId: '@hermes_second:example.com',
          requesterId: '@second:example.com',
          at: 2500,
        );
        await harness.emit(AssistantConsent(requests: [request, second]));
        await harness.tap(_acceptKey);
        expect(find.textContaining('Try again'), findsOneWidget);

        await harness.emit(AssistantConsent(requests: [second]));

        expect(find.textContaining('Alice asks'), findsOneWidget);
        expect(find.textContaining('Try again'), findsNothing);
      },
      failure: const AssistantConsentAnswerFailed(),
    );

    _test('an error does not stay on the next request', (harness) async {
      await harness.askAndTap(request, _acceptKey);
      expect(find.textContaining('Try again'), findsOneWidget);

      await harness.emit(const AssistantConsent());
      await harness.emit(AssistantConsent(requests: [request]));

      expect(find.textContaining('Try again'), findsNothing);
    }, failure: const AssistantConsentAnswerFailed());
  });
}
