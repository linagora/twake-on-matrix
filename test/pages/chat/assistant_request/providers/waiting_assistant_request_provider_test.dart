import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source.provider.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';
import 'package:twake_chat/pages/chat/assistant_request/providers/waiting_assistant_request_provider.dart';

const _me = '@me:example.com';
const _roomId = '!dm:example.com';

class _LoadHeldSource implements AssistantConsentSource {
  _LoadHeldSource(this.consent);

  final AssistantConsent consent;
  final loading = Completer<void>();
  final calls = <String>[];

  @override
  Future<void> loadStoredConsent({
    required String userId,
    required String roomId,
  }) {
    calls.add('load');
    return loading.future;
  }

  @override
  Stream<AssistantConsent> watchConsent({
    required String userId,
    required String roomId,
  }) {
    calls.add('watch');
    return Stream.value(consent);
  }

  @override
  Future<void> saveAnswer({
    required String userId,
    required String roomId,
    required String assistantId,
    required bool accepted,
  }) async {}
}

class _CurrentSource extends Notifier<AssistantConsentSource> {
  _CurrentSource(this._initial);

  final AssistantConsentSource _initial;

  @override
  AssistantConsentSource build() => _initial;

  void replace(AssistantConsentSource next) => state = next;
}

AssistantRequest _requestBy(String assistantId) => AssistantRequest(
  assistantId: assistantId,
  requesterId: '@asker:example.com',
  at: DateTime.fromMillisecondsSinceEpoch(2000),
);

void main() {
  final waiting = waitingAssistantRequestProvider(userId: _me, roomId: _roomId);
  final firstRequest = _requestBy('@hermes_first:example.com');
  final secondRequest = _requestBy('@hermes_second:example.com');

  late _LoadHeldSource first;
  late NotifierProvider<_CurrentSource, AssistantConsentSource> current;
  late ProviderContainer container;

  setUp(() {
    first = _LoadHeldSource(AssistantConsent(requests: [firstRequest]));
    current = NotifierProvider(() => _CurrentSource(first));
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        assistantConsentSourceProvider.overrideWith(
          (ref) => ref.watch(current),
        ),
      ],
    );
  });

  test('watches the room only after the stored consent is loaded', () async {
    container.listen(waiting, (_, _) {});
    await pumpEventQueue();

    expect(first.calls, ['load']);
    expect(container.read(waiting).isLoading, isTrue);

    first.loading.complete();
    await pumpEventQueue();

    expect(first.calls, ['load', 'watch']);
    expect(container.read(waiting).value, firstRequest);
  });

  test('a load that ends after the card left never watches the room', () async {
    final shown = container.listen(waiting, (_, _) {});
    await pumpEventQueue();
    shown.close();
    await pumpEventQueue();

    first.loading.complete();
    await pumpEventQueue();

    expect(first.calls, ['load']);
  });

  test(
    'a load that ends after the source changed never watches the old source',
    () async {
      container.listen(waiting, (_, _) {});
      await pumpEventQueue();
      final second = _LoadHeldSource(
        AssistantConsent(requests: [secondRequest]),
      );
      container.read(current.notifier).replace(second);
      await pumpEventQueue();

      first.loading.complete();
      second.loading.complete();
      await pumpEventQueue();

      expect(first.calls, ['load']);
      expect(second.calls, ['load', 'watch']);
      expect(container.read(waiting).value, secondRequest);
    },
  );
}
