import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_consent_store.dart';
import 'package:twake_chat/domain/analytics/analytics_event.dart';
import 'package:twake_chat/domain/analytics/analytics_sender.dart';
import 'package:twake_chat/domain/analytics/analytics_tracker.dart';
import 'package:twake_chat/domain/analytics/display_settings_analytics.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';

/// Anonymous usage measurement (DECISION.md D60): nothing is queued or sent
/// before a yes, nor without a [sender] (no side service in the well-known).
class AnalyticsService implements AnalyticsTracker {
  AnalyticsService({
    required AnalyticsConsentStore consent,
    this.sender,
    DateTime Function()? now,
    this.flushInterval = const Duration(seconds: 5),
  }) : _store = consent,
       _now = now ?? DateTime.now;

  final AnalyticsSender? sender;
  final Duration flushInterval;
  final AnalyticsConsentStore _store;
  final DateTime Function() _now;
  final _queue = <AnalyticsEvent>[];
  AnalyticsConsent? _consent;
  Timer? _timer;
  bool _snapshotSent = false;

  bool get granted => _consent?.granted ?? false;

  bool get needsAsking => sender != null && _consent == null;

  /// Reads the consent again: at start, and when another device changed it.
  /// A no drops what waits.
  Future<void> start() async {
    _consent = await _store.read();
    if (!granted) _drop();
  }

  Future<void> answer({required bool granted}) async {
    final consent = AnalyticsConsent(granted: granted, at: _now());
    _consent = consent;
    if (granted) {
      track('analytics_consent_given');
    } else {
      _drop();
    }
    await _store.write(consent);
  }

  @override
  void track(String name, [Map<String, Object?> properties = const {}]) {
    if (!granted || sender == null) return;
    _queue.add(AnalyticsEvent(name: name, properties: properties, at: _now()));
    _timer ??= Timer(flushInterval, () => unawaited(flush()));
  }

  void trackSettingsSnapshot(
    DisplayPreferencesState state, {
    required String os,
    required String language,
  }) {
    if (!granted || _snapshotSent) return;
    _snapshotSent = true;
    track(
      'settings_snapshot',
      settingsSnapshotProperties(state, os: os, language: language),
    );
  }

  /// Sends what waits, once. A failed batch is dropped, never sent again.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    final target = sender;
    if (target == null || _queue.isEmpty) return;
    final batch = List.of(_queue);
    _queue.clear();
    try {
      await target.send(batch);
    } catch (exception, stackTrace) {
      Logs().w('AnalyticsService::flush', exception, stackTrace);
    }
  }

  Future<void> onBackground() => flush();

  void _drop() {
    _queue.clear();
    _timer?.cancel();
    _timer = null;
  }
}
