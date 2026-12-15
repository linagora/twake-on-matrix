import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source.provider.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';
import 'package:twake_chat/pages/chat/assistant_request/providers/assistant_request_answer_controller.dart';

typedef _Saved = ({
  String userId,
  String roomId,
  String assistantId,
  bool accepted,
});

class _HeldSource implements AssistantConsentSource {
  final hold = Completer<void>();
  final saved = <_Saved>[];

  @override
  Stream<AssistantConsent> watchConsent({
    required String userId,
    required String roomId,
  }) => const Stream.empty();

  @override
  Future<void> loadStoredConsent({
    required String userId,
    required String roomId,
  }) async {}

  @override
  Future<void> saveAnswer({
    required String userId,
    required String roomId,
    required String assistantId,
    required bool accepted,
  }) async {
    saved.add((
      userId: userId,
      roomId: roomId,
      assistantId: assistantId,
      accepted: accepted,
    ));
    await hold.future;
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
  final answerOf = assistantRequestAnswerControllerProvider(
    userId: me,
    roomId: roomId,
    request: request,
  );

  late _HeldSource source;
  late ProviderContainer container;

  setUp(() {
    source = _HeldSource();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [assistantConsentSourceProvider.overrideWithValue(source)],
    );
  });

  Future<void> answerWhileShown() async {
    final shown = container.listen(answerOf, (_, _) {});
    unawaited(container.read(answerOf.notifier).answer(accepted: true));
    await pumpEventQueue();
    shown.close();
    await pumpEventQueue();
  }

  test('saves the answer for the assistant of the request', () async {
    await answerWhileShown();

    expect(source.saved, [
      (
        userId: me,
        roomId: roomId,
        assistantId: request.assistantId,
        accepted: true,
      ),
    ]);
  });

  test(
    'a save still running when the card left is loading on return',
    () async {
      await answerWhileShown();

      expect(container.read(answerOf).isLoading, isTrue);

      source.hold.complete();
      await pumpEventQueue();

      expect(container.read(answerOf).hasValue, isTrue);
    },
  );

  test('a save that ends after the container is disposed is dropped', () async {
    final shown = container.listen(answerOf, (_, _) {});
    final answering = container.read(answerOf.notifier).answer(accepted: true);
    await pumpEventQueue();
    shown.close();
    container.dispose();

    source.hold.complete();

    await expectLater(answering, completes);
  });
}
