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

  AnalyticsConsent? _stored;

  AnalyticsConsent? _pending;

  AnalyticsConsent? _writing;

  Future<void> _writes = Future.value();

  AnalyticsConsent? _overruledYes;

  AnalyticsConsent? _unreadNo;

  ({AnalyticsConsent yes, AnalyticsConsent? replaced})? _unreadYes;
  Timer? _timer;
  AnalyticsVisit? _visit;
  Future<void> _visitWork = Future.value();
  Future<void>? _snapshot;

  int _generation = 0;

  int _refusals = 0;

  bool get granted => _consent?.granted ?? false;

  bool get needsAsking => sender != null && _consent == null;

  Future<void> start() async {
    final read = await _store.read();
    if (_isSame(read, _writing) || _isSame(read, _overruledYes)) return;
    if (_isOlderThanUnreadNo(read) || _isOlderThanUnreadYes(read)) return;
    final knownNo = _unreadNo;
    _unreadNo = null;
    _unreadYes = null;
    if (read?.granted == false &&
        !_isSame(read, _stored) &&
        !_isSame(read, knownNo)) {
      _refusals++;
    }
    _stored = read;
    if (_pending != null && (read?.granted ?? false)) return;
    _consent = read;
    if (!granted) await _revoke();
  }

  bool _isOlderThanUnreadNo(AnalyticsConsent? read) {
    final no = _unreadNo;
    if (no == null) return false;
    if (read == null || read.at.isBefore(no.at)) return true;
    return read.granted && read.at.isAtSameMomentAs(no.at);
  }

  bool _isOlderThanUnreadYes(AnalyticsConsent? read) {
    final unread = _unreadYes;
    if (unread == null) return false;
    if (read == null || _isSame(read, unread.replaced)) return true;
    return read.granted && read.at.isBefore(unread.yes.at);
  }

  static bool _isSame(AnalyticsConsent? a, AnalyticsConsent? b) =>
      a != null &&
      b != null &&
      a.granted == b.granted &&
      a.at.isAtSameMomentAs(b.at);

  Future<void> answer({required bool granted}) {
    final consent = AnalyticsConsent(granted: granted, at: _now());
    final refusals = _refusals;
    _pending = consent;
    if (!granted) unawaited(_applyNo(consent));
    final write = _writes.then((_) => _write(consent, refusals));
    _writes = write.then((_) {}, onError: (_) {});
    return write;
  }

  Future<void> _write(AnalyticsConsent consent, int refusals) async {
    final replaced = _stored;
    _writing = consent;
    try {
      await _store.write(consent);
    } catch (error, stack) {
      _writing = null;
      if (_endPending(consent)) {
        if (consent.granted) {
          _consent = _stored;
          await _readAgain();
        } else {
          _unreadNo = consent;
        }
      }
      Error.throwWithStackTrace(error, stack);
    }
    _writing = null;
    final isLast = _endPending(consent);
    if (consent.granted && refusals != _refusals) {
      _overruledYes = consent;
      return isLast ? _keepRefusal() : null;
    }
    _stored = consent;
    _unreadNo = consent.granted ? null : consent;
    _unreadYes = consent.granted ? (yes: consent, replaced: replaced) : null;
    if (!isLast) return;
    _consent = consent;
    if (consent.granted) return track('analytics_consent_given');
    await _visitWork;
  }

  Future<void> _readAgain() async {
    try {
      await start();
    } catch (_) {
      return;
    }
  }

  bool _endPending(AnalyticsConsent consent) {
    if (!identical(_pending, consent)) return false;
    _pending = null;
    return true;
  }

  Future<void> _keepRefusal() async {
    final refusal = _consent;
    if (refusal == null) return;
    try {
      await _store.write(refusal);
      _stored = refusal;
    } catch (_) {}
  }

  @override
  void track(String name, [Map<String, Object?> properties = const {}]) {
    if (!granted || sender == null) return;
    final at = _now();
    _queue.add(AnalyticsEvent(name: name, properties: properties, at: at));
    _visitWork = _visitWork.then((_) => _touchVisit(at));
    _timer ??= Timer(flushInterval, () => unawaited(flush()));
  }

  Future<void> trackSettingsSnapshot(
    DisplayPreferencesState state, {
    required String os,
    required String language,
  }) => _snapshot ??= _trackSnapshot(
    state,
    os: os,
    language: language,
  ).whenComplete(() => _snapshot = null);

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
    } catch (_) {}
  }

  Future<void> onBackground() => flush();

  Future<void> _trackSnapshot(
    DisplayPreferencesState state, {
    required String os,
    required String language,
  }) async {
    while (granted && sender != null) {
      if (!await _claimWeek(isoWeekOf(_now()))) return;
      if (granted) {
        return track(
          'settings_snapshot',
          settingsSnapshotProperties(state, os: os, language: language),
        );
      }
      await _releaseWeek();
    }
  }

  Future<void> _releaseWeek() async {
    try {
      await _device.writeSnapshotWeek('');
    } catch (_) {}
  }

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
    } catch (_) {}
  }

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
