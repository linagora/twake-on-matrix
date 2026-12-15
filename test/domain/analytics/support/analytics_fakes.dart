import 'dart:async';

import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_consent_store.dart';
import 'package:twake_chat/domain/analytics/analytics_device_store.dart';
import 'package:twake_chat/domain/analytics/analytics_event.dart';
import 'package:twake_chat/domain/analytics/analytics_sender.dart';
import 'package:twake_chat/domain/analytics/analytics_tracker.dart';

class FakeConsentStore implements AnalyticsConsentStore {
  FakeConsentStore([this.stored]);

  AnalyticsConsent? stored;
  final writes = <AnalyticsConsent>[];

  Object? failWritesWith;

  Completer<void>? readGate;
  Completer<void>? writeGate;

  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  void changed() => _changes.add(null);

  @override
  Future<AnalyticsConsent?> read() async {
    final value = stored;
    await readGate?.future;
    return value;
  }

  @override
  Future<void> write(AnalyticsConsent consent) async {
    await writeGate?.future;
    final failure = failWritesWith;
    if (failure != null) throw failure;
    writes.add(consent);
    stored = consent;
  }
}

class SyncedConsentStore extends FakeConsentStore {
  SyncedConsentStore([super.stored]);

  @override
  Future<void> write(AnalyticsConsent consent) async {
    final synced = stored;
    await super.write(consent);
    stored = synced;
  }

  void echo([AnalyticsConsent? consent]) {
    final value = consent ?? writes.last;
    stored = AnalyticsConsent(
      granted: value.granted,
      at: DateTime.parse(value.at.toUtc().toIso8601String()),
    );
  }
}

class FakeDeviceStore implements AnalyticsDeviceStore {
  FakeDeviceStore({this.visit, this.snapshotWeek});

  AnalyticsVisit? visit;
  String? snapshotWeek;

  bool failWrites = false;

  @override
  Future<AnalyticsVisit?> readVisit() async => visit;

  @override
  Future<void> writeVisit(AnalyticsVisit value) async {
    if (failWrites) throw Exception('storage blocked');
    visit = value;
  }

  Completer<void>? forgetGate;

  @override
  Future<void> forgetVisit() async {
    await forgetGate?.future;
    visit = null;
  }

  @override
  Future<String?> readSnapshotWeek() async => snapshotWeek;

  @override
  Future<void> writeSnapshotWeek(String week) async {
    if (failWrites) throw Exception('storage blocked');
    snapshotWeek = week;
  }
}

class FakeSender implements AnalyticsSender {
  final batches = <List<AnalyticsEvent>>[];
  final visits = <String>[];
  final stillAllowed = <bool Function()>[];
  Object? failWith;

  Completer<void>? gate;

  @override
  Future<void> send(
    List<AnalyticsEvent> events, {
    required String visit,
    required bool Function() isStillAllowed,
  }) async {
    batches.add(List.of(events));
    visits.add(visit);
    stillAllowed.add(isStillAllowed);
    await gate?.future;
    final failure = failWith;
    if (failure != null) throw failure;
  }
}

class RecordingTracker implements AnalyticsTracker {
  final tracked = <({String name, Map<String, Object?> properties})>[];

  @override
  void track(String name, [Map<String, Object?> properties = const {}]) =>
      tracked.add((name: name, properties: properties));
}
