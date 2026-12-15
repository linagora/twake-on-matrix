import 'dart:async';

import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/analytics/matrix_analytics_consent_store.dart';

class SlowAccount extends Fake implements Client {
  @override
  final String? userID = '@me:example.com';

  @override
  final Map<String, BasicEvent> accountData = {};

  @override
  Future<void>? get accountDataLoading => Future.value();

  @override
  final onSync = CachedStreamController<SyncUpdate>();

  Completer<void>? writeGate;
  Object? writeFailure;
  int writes = 0;

  bool gateEach = false;
  final _gates = <Completer<void>>[];

  void end(int index) => _gates[index].complete();

  void fail(int index) => _gates[index].completeError(Exception('offline'));

  void synced({required bool granted, required String at}) =>
      accountData[analyticsConsentAccountDataType] = BasicEvent(
        type: analyticsConsentAccountDataType,
        content: {'granted': granted, 'at': at},
      );

  @override
  Future<void> setAccountData(
    String userId,
    String type,
    Map<String, Object?> body,
  ) async {
    writes++;
    if (gateEach) {
      final gate = Completer<void>();
      _gates.add(gate);
      await gate.future;
    }
    await writeGate?.future;
    final failure = writeFailure;
    if (failure != null) throw failure;
  }
}
