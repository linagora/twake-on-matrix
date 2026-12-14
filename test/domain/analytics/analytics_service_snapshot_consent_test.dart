import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';

import 'support/analytics_fakes.dart';
import 'support/scripted_consent_store.dart';

/// The settings snapshot of the week against an answer that changes while the
/// week is being claimed in the device storage.
void main() {
  final monday = DateTime.utc(2026, 12, 10, 9);
  late FakeConsentStore consent;
  late SnapshotGatedDeviceStore device;
  late FakeSender sender;
  late AnalyticsService service;
  late Future<void> claiming;

  setUp(() async {
    consent = FakeConsentStore(
      AnalyticsConsent(
        granted: true,
        at: monday.subtract(const Duration(days: 1)),
      ),
    );
    device = SnapshotGatedDeviceStore();
    sender = FakeSender();
    service = AnalyticsService(
      consent: consent,
      device: device,
      sender: sender,
      now: () => monday,
    );
    await service.start();
  });

  Future<void> tellSettings() => service.trackSettingsSnapshot(
    const DisplayPreferencesState(),
    os: 'android',
    language: 'fr',
  );

  Future<List<String>> sentNames() async {
    await service.flush();
    return [
      for (final batch in sender.batches)
        for (final event in batch) event.name,
    ];
  }

  /// The week is being claimed when the user says no.
  Future<void> noWhileClaiming() async {
    device.snapshotGate = Completer();
    claiming = tellSettings();
    await pumpEventQueue();
    await service.answer(granted: false);
  }

  test('a no while the week is claimed queues nothing', () async {
    await noWhileClaiming();
    device.snapshotGate!.complete();
    await claiming;

    expect(await sentNames(), isEmpty);
  });

  test('a later Allow in the same week still sends the snapshot', () async {
    await noWhileClaiming();
    device.snapshotGate!.complete();
    await claiming;

    await service.answer(granted: true);
    await tellSettings();

    expect(await sentNames(), contains('settings_snapshot'));
  });

  test('an Allow back while the first claim is pending sends exactly one '
      'snapshot', () async {
    await noWhileClaiming();
    await service.answer(granted: true);
    final again = tellSettings();
    device.snapshotGate!.complete();
    await Future.wait([claiming, again]);

    final names = await sentNames();
    expect(names.where((n) => n == 'settings_snapshot'), hasLength(1));
  });
}
