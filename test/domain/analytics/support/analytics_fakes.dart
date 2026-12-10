import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_consent_store.dart';
import 'package:twake_chat/domain/analytics/analytics_event.dart';
import 'package:twake_chat/domain/analytics/analytics_sender.dart';
import 'package:twake_chat/domain/analytics/analytics_tracker.dart';

/// The consent kept in the account data, in memory.
class FakeConsentStore implements AnalyticsConsentStore {
  FakeConsentStore([this.stored]);

  AnalyticsConsent? stored;
  final writes = <AnalyticsConsent>[];

  @override
  Future<AnalyticsConsent?> read() async => stored;

  @override
  Future<void> write(AnalyticsConsent consent) async {
    writes.add(consent);
    stored = consent;
  }
}

/// A sender that keeps every batch it was given; it can fail.
class FakeSender implements AnalyticsSender {
  final batches = <List<AnalyticsEvent>>[];
  Object? failWith;

  @override
  Future<void> send(List<AnalyticsEvent> events) async {
    batches.add(List.of(events));
    final failure = failWith;
    if (failure != null) throw failure;
  }
}

/// A tracker that only remembers what it was told.
class RecordingTracker implements AnalyticsTracker {
  final tracked = <({String name, Map<String, Object?> properties})>[];

  @override
  void track(String name, [Map<String, Object?> properties = const {}]) =>
      tracked.add((name: name, properties: properties));
}
