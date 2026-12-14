import 'dart:async';

import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/analytics/matrix_analytics_consent_store.dart';

/// An account whose `setAccountData` waits for the test, and whose
/// `accountData` only changes when the test says the sync brought it.
class SlowAccount extends Fake implements Client {
  @override
  final String? userID = '@me:example.com';

  @override
  final Map<String, BasicEvent> accountData = {};

  @override
  Future<void>? get accountDataLoading => Future.value();

  @override
  final onSync = CachedStreamController<SyncUpdate>();

  /// While set and not completed, a write waits; it then fails with
  /// [writeFailure] if set.
  Completer<void>? writeGate;
  Object? writeFailure;
  int writes = 0;

  /// The sync brought this consent into the account data.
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
    await writeGate?.future;
    final failure = writeFailure;
    if (failure != null) throw failure;
  }
}
