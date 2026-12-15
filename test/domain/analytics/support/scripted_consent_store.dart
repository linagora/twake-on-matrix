import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';

import 'analytics_fakes.dart';

class ScriptedConsentStore extends SyncedConsentStore {
  ScriptedConsentStore([super.stored]);

  final log = <String>[];
  final _gates = <Completer<void>>[];

  static String _name(AnalyticsConsent c) => c.granted ? 'yes' : 'no';

  @override
  Future<void> write(AnalyticsConsent consent) async {
    final gate = Completer<void>();
    _gates.add(gate);
    log.add('start ${_name(consent)}');
    try {
      await gate.future;
    } catch (_) {
      log.add('failed ${_name(consent)}');
      rethrow;
    }
    await super.write(consent);
    log.add('end ${_name(consent)}');
  }

  void finish(int index) => _gates[index].complete();

  void fail(int index) => _gates[index].completeError(Exception('offline'));

  Future<void> settleAll({bool failing = false}) async {
    await pumpEventQueue();
    for (var i = 0; i < _gates.length; i++) {
      if (_gates[i].isCompleted) continue;
      failing ? fail(i) : finish(i);
      await pumpEventQueue();
    }
  }
}

class SnapshotGatedDeviceStore extends FakeDeviceStore {
  Completer<void>? snapshotGate;

  @override
  Future<void> writeSnapshotWeek(String week) async {
    await snapshotGate?.future;
    return super.writeSnapshotWeek(week);
  }
}
