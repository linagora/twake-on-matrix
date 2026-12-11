import 'dart:async';

import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_consent_store.dart';
import 'package:twake_chat/domain/analytics/analytics_device_store.dart';
import 'package:twake_chat/domain/analytics/analytics_event.dart';
import 'package:twake_chat/domain/analytics/analytics_ids.dart';
import 'package:twake_chat/domain/analytics/analytics_sender.dart';
import 'package:twake_chat/domain/analytics/analytics_tracker.dart';
import 'package:twake_chat/domain/analytics/display_settings_analytics.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';

/// Anonymous usage measurement (DECISION.md D60): nothing is queued or sent
/// before a yes, nor without a [sender] (no side service in the well-known).
class AnalyticsService implements AnalyticsTracker {
  AnalyticsService({
    required AnalyticsConsentStore consent,
    required AnalyticsDeviceStore device,
    this.sender,
    DateTime Function()? now,
    this.flushInterval = const Duration(seconds: 5),
  }) : _store = consent,
       _device = device,
       _now = now ?? DateTime.now;

  static const visitIdleLimit = Duration(minutes: 30);

  final AnalyticsSender? sender;
  final Duration flushInterval;
  final AnalyticsConsentStore _store;
  final AnalyticsDeviceStore _device;
  final DateTime Function() _now;
  final _queue = <AnalyticsEvent>[];
  AnalyticsConsent? _consent;
  Timer? _timer;
  AnalyticsVisit? _visit;
  Future<void> _visitWork = Future.value();
  Future<void>? _snapshot;

  /// Counts the nos: a batch handed out under an older one is never posted.
  int _generation = 0;

  bool get granted => _consent?.granted ?? false;

  bool get needsAsking => sender != null && _consent == null;

  /// Reads the consent again: at start, and when another device changed it.
  /// A no drops what waits and forgets the visit.
  Future<void> start() async {
    _consent = await _store.read();
    if (!granted) await _revoke();
  }

  /// Writes the answer. A failed write throws and leaves the previous consent
  /// in effect.
  Future<void> answer({required bool granted}) async {
    final previous = _consent;
    final consent = AnalyticsConsent(granted: granted, at: _now());
    final revoking = granted ? Future<void>.value() : _applyNo(consent);
    try {
      await _store.write(consent);
    } catch (_) {
      _consent = previous;
      rethrow;
    }
    await revoking;
    if (granted) {
      _consent = consent;
      track('analytics_consent_given');
    }
  }

  @override
  void track(String name, [Map<String, Object?> properties = const {}]) {
    if (!granted || sender == null) return;
    final at = _now();
    _queue.add(AnalyticsEvent(name: name, properties: properties, at: at));
    _visitWork = _visitWork.then((_) => _touchVisit(at));
    _timer ??= Timer(flushInterval, () => unawaited(flush()));
  }

  /// Once per ISO week and device, if the user said yes: the week is claimed
  /// in the device storage before the event is queued, and a storage that
  /// cannot keep it sends nothing.
  Future<void> trackSettingsSnapshot(
    DisplayPreferencesState state, {
    required String os,
    required String language,
  }) => _snapshot ??= _trackSnapshot(
    state,
    os: os,
    language: language,
  ).whenComplete(() => _snapshot = null);

  /// Sends what waits, once. A failed batch is dropped, never sent again.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    final target = sender;
    if (target == null || _queue.isEmpty) return;
    final batch = List.of(_queue);
    _queue.clear();
    final generation = _generation;
    try {
      await _visitWork;
      final visit = _visit;
      if (visit == null || generation != _generation) return;
      await target.send(
        batch,
        visit: visit.id,
        isStillAllowed: () => granted && generation == _generation,
      );
    } catch (_) {
      // A batch that fails is lost, by design.
    }
  }

  Future<void> onBackground() => flush();

  Future<void> _trackSnapshot(
    DisplayPreferencesState state, {
    required String os,
    required String language,
  }) async {
    if (!granted || sender == null) return;
    if (!await _claimWeek(isoWeekOf(_now()))) return;
    track(
      'settings_snapshot',
      settingsSnapshotProperties(state, os: os, language: language),
    );
  }

  /// True when [week] was not told yet and is now kept as told.
  Future<bool> _claimWeek(String week) async {
    try {
      if (await _device.readSnapshotWeek() == week) return false;
      await _device.writeSnapshotWeek(week);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _applyNo(AnalyticsConsent consent) {
    _consent = consent;
    return _revoke();
  }

  Future<void> _revoke() {
    _generation++;
    _queue.clear();
    _timer?.cancel();
    _timer = null;
    return _visitWork = _visitWork.then((_) => _forgetVisit());
  }

  Future<void> _forgetVisit() async {
    _visit = null;
    try {
      await _device.forgetVisit();
    } catch (_) {
      // The memory is clear; the device will be at the next no.
    }
  }

  /// Keeps the visit of an event at [at]: the one in progress, or a new one
  /// after more than 30 minutes without an event. A storage that fails
  /// leaves the visit in memory.
  Future<void> _touchVisit(DateTime at) async {
    try {
      _visit ??= await _device.readVisit();
      final idle = at.difference(_visit?.lastAt ?? at);
      final id = _visit == null || idle > visitIdleLimit
          ? newVisitId()
          : _visit!.id;
      _visit = AnalyticsVisit(id: id, lastAt: at);
      await _device.writeVisit(_visit!);
    } catch (_) {
      _visit ??= AnalyticsVisit(id: newVisitId(), lastAt: at);
    }
  }
}
