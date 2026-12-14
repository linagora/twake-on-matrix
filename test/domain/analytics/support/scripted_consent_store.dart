import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';

import 'analytics_fakes.dart';

/// A synced consent store whose every write waits for the test to finish it
/// (or fail it), and which logs when each write starts and ends.
class ScriptedConsentStore extends SyncedConsentStore {
  ScriptedConsentStore([super.stored]);

  /// `start yes`, `end yes`, `failed no`... in the order they happened.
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

  /// The [index]th write started ends well.
  void finish(int index) => _gates[index].complete();

  /// The [index]th write started fails.
  void fail(int index) => _gates[index].completeError(Exception('offline'));

  /// Ends every write, those that start meanwhile too, one after the other.
  Future<void> settleAll({bool failing = false}) async {
    await pumpEventQueue();
    for (var i = 0; i < _gates.length; i++) {
      if (_gates[i].isCompleted) continue;
      failing ? fail(i) : finish(i);
      await pumpEventQueue();
    }
  }
}

/// A device whose write of the snapshot week waits while [snapshotGate] is set.
class SnapshotGatedDeviceStore extends FakeDeviceStore {
  Completer<void>? snapshotGate;

  @override
  Future<void> writeSnapshotWeek(String week) async {
    await snapshotGate?.future;
    return super.writeSnapshotWeek(week);
  }
}
