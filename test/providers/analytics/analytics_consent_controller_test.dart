import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/local/personalization/display_preferences_repository.provider.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/providers/analytics/analytics_consent_state.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

import '../../domain/analytics/support/analytics_fakes.dart';
import '../personalization/fake_display_preferences_repository.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 9);
  late FakeConsentStore consent;
  late FakeDeviceStore device;
  late FakeSender sender;
  late FakeDisplayPreferencesRepository preferences;
  late AnalyticsService service;
  late ProviderContainer container;

  AnalyticsConsentController controller() =>
      container.read(analyticsConsentControllerProvider.notifier);

  Future<AnalyticsConsentState> status() =>
      container.read(analyticsConsentControllerProvider.future);

  void build({AnalyticsConsent? stored}) {
    consent = FakeConsentStore(stored);
    device = FakeDeviceStore();
    sender = FakeSender();
    preferences = FakeDisplayPreferencesRepository(
      stored: const DisplayPreferencesState(
        searchStyle: ChatListSearchStyle.collapsing,
      ),
    );
    service = AnalyticsService(
      consent: consent,
      device: device,
      sender: sender,
      now: () => now,
    );
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        displayPreferencesRepositoryProvider.overrideWithValue(preferences),
        analyticsServiceProvider.overrideWith((ref) async {
          await service.start();
          return service;
        }),
      ],
    );
  }

  List<Map<String, Object?>> snapshots() => [
    for (final batch in sender.batches)
      for (final event in batch)
        if (event.name == 'settings_snapshot') event.properties,
  ];

  group('a consent that cannot be written', () {
    test('the failure reaches the caller', () async {
      build();
      await status();
      consent.failWritesWith = Exception('offline');

      await expectLater(
        controller().answer(granted: true, language: 'fr'),
        throwsException,
      );
    });

    test('the switch shows what is stored: a refused yes stays off', () async {
      build();
      await status();
      consent.failWritesWith = Exception('offline');

      await controller()
          .answer(granted: true, language: 'fr')
          .then((_) {}, onError: (_) {});

      final shown = await status();
      expect(shown.granted, isFalse);
      expect(shown.needsAsking, isTrue);
    });

    test('the switch shows what is stored: a refused no stays on', () async {
      build(stored: AnalyticsConsent(granted: true, at: now));
      await status();
      consent.failWritesWith = Exception('offline');

      await controller()
          .answer(granted: false, language: 'fr')
          .then((_) {}, onError: (_) {});

      expect((await status()).granted, isTrue);
      expect(service.granted, isTrue);
    });
  });

  group('the settings snapshot', () {
    test('waits for the stored display choices, never the defaults', () async {
      build(stored: AnalyticsConsent(granted: true, at: now));
      await status();
      preferences.holdLoads();

      final reporting = controller().reportSettingsSnapshot(language: 'fr');
      await pumpEventQueue();
      await service.flush();
      expect(sender.batches, isEmpty);

      preferences.answer();
      await reporting;
      await service.flush();

      expect(snapshots().single['searchStyle'], 'collapsing');
    });

    test('is told once a week even when asked twice', () async {
      build(stored: AnalyticsConsent(granted: true, at: now));
      await status();

      await controller().reportSettingsSnapshot(language: 'fr');
      await controller().reportSettingsSnapshot(language: 'fr');
      await service.flush();

      expect(snapshots(), hasLength(1));
    });

    test('a yes in the settings sends it if the week was not told', () async {
      build(stored: AnalyticsConsent(granted: false, at: now));
      await status();

      await controller().answer(granted: true, language: 'fr');
      await service.flush();

      expect(snapshots().single['searchStyle'], 'collapsing');
      expect(snapshots().single['language'], 'fr');
    });

    test(
      'a yes in the settings sends nothing more if the week was told',
      () async {
        build(stored: AnalyticsConsent(granted: false, at: now));
        device.snapshotWeek = '2026-W50';
        await status();

        await controller().answer(granted: true, language: 'fr');
        await service.flush();

        expect(snapshots(), isEmpty);
      },
    );

    test('a no sends no snapshot', () async {
      build(stored: AnalyticsConsent(granted: true, at: now));
      await status();

      await controller().answer(granted: false, language: 'fr');
      await service.flush();

      expect(sender.batches, isEmpty);
    });
  });

  group('a provider disposed during an await', () {
    test('needsAsking raises nothing', () async {
      build(stored: AnalyticsConsent(granted: true, at: now));
      await status();
      consent.readGate = Completer();
      final asking = controller().needsAsking();
      await pumpEventQueue();

      container.dispose();
      consent.readGate!.complete();

      await expectLater(asking, completes);
    });

    test('reportSettingsSnapshot raises nothing', () async {
      build(stored: AnalyticsConsent(granted: true, at: now));
      consent.readGate = Completer();
      final reporting = controller().reportSettingsSnapshot(language: 'fr');
      await pumpEventQueue();

      container.dispose();
      consent.readGate!.complete();

      await expectLater(reporting, completes);
    });
  });
}
