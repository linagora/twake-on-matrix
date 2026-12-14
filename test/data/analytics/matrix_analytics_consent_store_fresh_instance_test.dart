import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/analytics/matrix_analytics_consent_store.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';

import 'support/slow_account.dart';

/// The store of an account is built again (the provider rebuilds) while the
/// account data still holds the answer given before the write.
void main() {
  const yesAt = '2026-12-10T09:00:00.000Z';
  final noAt = DateTime.utc(2026, 12, 10, 10);
  late SlowAccount account;
  late MatrixAnalyticsConsentStore writer;

  AnalyticsConsent answer({required bool granted, required DateTime at}) =>
      AnalyticsConsent(granted: granted, at: at);

  Future<bool?> readByNewStore() async =>
      (await MatrixAnalyticsConsentStore(account).read())?.granted;

  setUp(() {
    account = SlowAccount()..synced(granted: true, at: yesAt);
    writer = MatrixAnalyticsConsentStore(account);
  });

  test(
    'a No being written is read by a new store on the same client',
    () async {
      account.writeGate = Completer();
      final writing = writer.write(answer(granted: false, at: noAt));
      await pumpEventQueue();

      expect(await readByNewStore(), isFalse);

      account.writeGate!.complete();
      await writing;
    },
  );

  test(
    'a No written is read by a new store before the sync brings it',
    () async {
      await writer.write(answer(granted: false, at: noAt));

      expect(await readByNewStore(), isFalse);
    },
  );

  test('a No that failed to write is not read: the cached yes is', () async {
    account.writeFailure = Exception('offline');
    await expectLater(
      writer.write(answer(granted: false, at: noAt)),
      throwsException,
    );

    expect(await readByNewStore(), isTrue);
  });

  test('a later Yes written is read as yes', () async {
    await writer.write(answer(granted: false, at: noAt));
    await writer.write(
      answer(granted: true, at: noAt.add(const Duration(minutes: 1))),
    );

    expect(await readByNewStore(), isTrue);
  });

  test('a newer yes in the account data is read as yes', () async {
    await writer.write(answer(granted: false, at: noAt));
    account.synced(granted: true, at: '2026-12-10T11:00:00.000Z');

    expect(await readByNewStore(), isTrue);
  });
}
