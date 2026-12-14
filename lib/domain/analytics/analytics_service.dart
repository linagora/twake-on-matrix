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

/// The usage measurement (DECISION.md D60): nothing is queued or sent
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

  /// What the store held when last read or written.
  AnalyticsConsent? _stored;

  /// The last answer given here, until its write ends: an older one that ends
  /// meanwhile changes nothing.
  AnalyticsConsent? _pending;

  /// The answer being written: the sync may give it back before the write ends.
  AnalyticsConsent? _writing;

  /// Writes one answer at a time, so the server keeps the last one.
  Future<void> _writes = Future.value();

  /// A yes stored after a refusal it must not replace: its echo is ignored.
  AnalyticsConsent? _overruledYes;

  /// The no said here that the store has not given back yet: reads follow the
  /// sync, so an older yes may still come out of it.
  AnalyticsConsent? _unreadNo;

  /// The yes said here that the store has not given back yet, with the consent
  /// it replaced: the sync may still bring that older one.
  ({AnalyticsConsent yes, AnalyticsConsent? replaced})? _unreadYes;
  Timer? _timer;
  AnalyticsVisit? _visit;
  Future<void> _visitWork = Future.value();
  Future<void>? _snapshot;

  /// Counts the nos: a batch handed out under an older one is never posted.
  int _generation = 0;

  /// Counts the new refusals read from the store: one that arrives while a
  /// local answer is being written outranks that answer. The no already known,
  /// read again, is not one: the user may be changing it.
  int _refusals = 0;

  bool get granted => _consent?.granted ?? false;

  bool get needsAsking => sender != null && _consent == null;

  /// Reads the consent again: at start, and when another device changed it.
  /// A no drops what waits and forgets the visit.
  Future<void> start() async {
    final read = await _store.read();
    if (_isSame(read, _writing) || _isSame(read, _overruledYes)) return;
    if (_isOlderThanUnreadNo(read) || _isOlderThanUnreadYes(read)) return;
    _unreadNo = null;
    _unreadYes = null;
    if (read?.granted == false && !_isSame(read, _stored)) _refusals++;
    _stored = read;
    // The answer being written decides, unless a refusal comes.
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

  /// Only the no this yes replaced is ignored, never one of another device,
  /// whatever its date: clocks differ, and a refusal always wins.
  bool _isOlderThanUnreadYes(AnalyticsConsent? read) {
    final unread = _unreadYes;
    if (unread == null) return false;
    if (read == null || _isSame(read, unread.replaced)) return true;
    return read.granted && read.at.isBefore(unread.yes.at);
  }

  /// The store gives the date back in UTC: `==` would tell them apart.
  static bool _isSame(AnalyticsConsent? a, AnalyticsConsent? b) =>
      a != null &&
      b != null &&
      a.granted == b.granted &&
      a.at.isAtSameMomentAs(b.at);

  /// Writes the answer, after those before it. A no applies at once, a yes
  /// once written, and only the last answer counts. A failed write throws and
  /// puts back what is stored.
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
    } catch (_) {
      _writing = null;
      if (_endPending(consent)) {
        _consent = _stored;
        // The server may have kept it all the same.
        await start();
      }
      rethrow;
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

  /// True when [consent] is the last answer given here.
  bool _endPending(AnalyticsConsent consent) {
    if (!identical(_pending, consent)) return false;
    _pending = null;
    return true;
  }

  /// The yes was stored after a no read meanwhile, and may have replaced it
  /// on the server: write the no again, so the next sync does not grant.
  Future<void> _keepRefusal() async {
    final refusal = _consent;
    if (refusal == null) return;
    try {
      await _store.write(refusal);
      _stored = refusal;
    } catch (_) {
      // The no is held here; another sync will say what the server keeps.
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
    while (granted && sender != null) {
      if (!await _claimWeek(isoWeekOf(_now()))) return;
      if (granted) {
        return track(
          'settings_snapshot',
          settingsSnapshotProperties(state, os: os, language: language),
        );
      }
      // A no came during the claim: the next yes tells the week.
      await _releaseWeek();
    }
  }

  Future<void> _releaseWeek() async {
    try {
      await _device.writeSnapshotWeek('');
    } catch (_) {
      // The week stays claimed: one snapshot less, never one too many.
    }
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
