import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';

import 'analytics_fakes.dart';
import 'scripted_consent_store.dart';

class AnswerHarness {
  AnswerHarness() {
    service = AnalyticsService(
      consent: store,
      device: FakeDeviceStore(),
      sender: sender,
      now: () => clock,
    );
  }

  static final launch = DateTime.utc(2026, 12, 10, 9);

  DateTime clock = launch;
  final store = ScriptedConsentStore();
  final sender = FakeSender();
  late final AnalyticsService service;

  Future<void> startGranted() async {
    store.stored = AnalyticsConsent(
      granted: true,
      at: launch.subtract(const Duration(days: 1)),
    );
    await service.start();
    expect(service.granted, isTrue);
  }

  Future<void> tap({required bool granted}) {
    clock = clock.add(const Duration(seconds: 1));
    return service.answer(granted: granted);
  }

  (Future<void>, Future<void>) tapFailing({required bool granted}) {
    final tapped = tap(granted: granted);
    return (tapped, expectLater(tapped, throwsException));
  }

  Future<void> expectOff() async {
    service.track('later');
    await service.flush();
    expect(service.granted, isFalse, reason: 'the user said no');
    expect(sender.batches, isEmpty);
  }
}

extension ConsentAt on DateTime {
  AnalyticsConsent asYes() => AnalyticsConsent(granted: true, at: this);

  AnalyticsConsent asNo() => AnalyticsConsent(granted: false, at: this);
}
