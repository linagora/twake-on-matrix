import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/local/personalization/display_preferences_repository.provider.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/analytics/analytics_consent_state.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

import '../../domain/analytics/support/analytics_fakes.dart';
import '../personalization/fake_display_preferences_repository.dart';

final _now = DateTime.utc(2026, 12, 10, 9);
const _user = '@me:example.com';

class _Account extends Fake implements Client {
  _Account(this.userID);

  @override
  final String? userID;
}

AnalyticsConsent _answered({required bool granted}) =>
    AnalyticsConsent(granted: granted, at: _now);

/// The controller on its fakes, with the display choices of the user stored.
class _Harness {
  _Harness({AnalyticsConsent? stored})
    : consent = FakeConsentStore(stored),
      device = FakeDeviceStore(),
      sender = FakeSender(),
      preferences = FakeDisplayPreferencesRepository(
        stored: const DisplayPreferencesState(
          searchStyle: ChatListSearchStyle.collapsing,
        ),
      ) {
    service = AnalyticsService(
      consent: consent,
      device: device,
      sender: sender,
      now: () => _now,
    );
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        activeMatrixClientProvider.overrideWithValue(_Account(_user)),
        displayPreferencesRepositoryProvider.overrideWithValue(preferences),
        analyticsServiceProvider.overrideWith((ref) async {
          await service.start();
          return service;
        }),
      ],
    );
  }

  final FakeConsentStore consent;
  final FakeDeviceStore device;
  final FakeSender sender;
  final FakeDisplayPreferencesRepository preferences;
  late final AnalyticsService service;
  late final ProviderContainer container;

  AnalyticsConsentController get controller =>
      container.read(analyticsConsentControllerProvider.notifier);

  Future<AnalyticsConsentState> status() =>
      container.read(analyticsConsentControllerProvider.future);

  Future<void> answer({required bool granted}) =>
      controller.answer(granted: granted, language: 'fr', account: _user);

  /// The answer, whatever its failure: the caller of the screen ignores it.
  Future<void> answerIgnoringFailure({required bool granted}) =>
      answer(granted: granted).then((_) {}, onError: (_) {});

  Future<void> reportSnapshot() =>
      controller.reportSettingsSnapshot(language: 'fr');

  List<Map<String, Object?>> snapshots() => [
    for (final batch in sender.batches)
      for (final event in batch)
        if (event.name == 'settings_snapshot') event.properties,
  ];
}

/// A harness whose first status is read, as when the screen is open.
Future<_Harness> _open({AnalyticsConsent? stored}) async {
  final harness = _Harness(stored: stored);
  await harness.status();
  return harness;
}

Future<_Harness> _openOffline({AnalyticsConsent? stored}) async {
  final harness = await _open(stored: stored);
  harness.consent.failWritesWith = Exception('offline');
  return harness;
}

void main() {
  _consentThatCannotBeWritten();
  _settingsSnapshot();
  _providerDisposedDuringAwait();
}

void _consentThatCannotBeWritten() {
  group('a consent that cannot be written', () {
    test('the failure reaches the caller', () async {
      final harness = await _openOffline();

      await expectLater(harness.answer(granted: true), throwsException);
    });

    test('the switch shows what is stored: a refused yes stays off', () async {
      final harness = await _openOffline();

      await harness.answerIgnoringFailure(granted: true);

      final shown = await harness.status();
      expect(shown.granted, isFalse);
      expect(shown.needsAsking, isTrue);
    });

    test('the switch shows what is stored: a refused no stays on', () async {
      final harness = await _openOffline(stored: _answered(granted: true));

      await harness.answerIgnoringFailure(granted: false);

      expect((await harness.status()).granted, isTrue);
      expect(harness.service.granted, isTrue);
    });
  });
}

void _settingsSnapshot() {
  group('the settings snapshot', () {
    test('waits for the stored display choices, never the defaults', () async {
      final harness = await _open(stored: _answered(granted: true));
      harness.preferences.holdLoads();

      final reporting = harness.reportSnapshot();
      await pumpEventQueue();
      await harness.service.flush();
      expect(harness.sender.batches, isEmpty);

      harness.preferences.answer();
      await reporting;
      await harness.service.flush();

      expect(harness.snapshots().single['searchStyle'], 'collapsing');
    });

    test('is told once a week even when asked twice', () async {
      final harness = await _open(stored: _answered(granted: true));

      await harness.reportSnapshot();
      await harness.reportSnapshot();
      await harness.service.flush();

      expect(harness.snapshots(), hasLength(1));
    });

    test('a yes in the settings sends it if the week was not told', () async {
      final harness = await _open(stored: _answered(granted: false));

      await harness.answer(granted: true);
      await harness.service.flush();

      expect(harness.snapshots().single['searchStyle'], 'collapsing');
      expect(harness.snapshots().single['language'], 'fr');
    });

    test(
      'a yes in the settings sends nothing more if the week was told',
      () async {
        final harness = _Harness(stored: _answered(granted: false));
        harness.device.snapshotWeek = '2026-W50';
        await harness.status();

        await harness.answer(granted: true);
        await harness.service.flush();

        expect(harness.snapshots(), isEmpty);
      },
    );

    test('a no sends no snapshot', () async {
      final harness = await _open(stored: _answered(granted: true));

      await harness.answer(granted: false);
      await harness.service.flush();

      expect(harness.sender.batches, isEmpty);
    });
  });
}

void _providerDisposedDuringAwait() {
  group('a provider disposed during an await', () {
    test('needsAsking raises nothing', () async {
      final harness = await _open(stored: _answered(granted: true));
      harness.consent.readGate = Completer();
      final asking = harness.controller.needsAsking();
      await pumpEventQueue();

      harness.container.dispose();
      harness.consent.readGate!.complete();

      await expectLater(asking, completes);
    });

    test('reportSettingsSnapshot raises nothing', () async {
      final harness = _Harness(stored: _answered(granted: true));
      harness.consent.readGate = Completer();
      final reporting = harness.reportSnapshot();
      await pumpEventQueue();

      harness.container.dispose();
      harness.consent.readGate!.complete();

      await expectLater(reporting, completes);
    });
  });
}
