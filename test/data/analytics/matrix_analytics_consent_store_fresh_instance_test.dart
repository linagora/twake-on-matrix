import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/analytics/matrix_analytics_consent_store.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';

import 'support/slow_account.dart';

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

  test('a No that failed to write is still read as no', () async {
    account.writeFailure = Exception('offline');
    await expectLater(
      writer.write(answer(granted: false, at: noAt)),
      throwsException,
    );

    expect(await readByNewStore(), isFalse);
  });

  test(
    'a Yes that failed to write after a refused No: the no is read',
    () async {
      account.writeFailure = Exception('offline');
      await expectLater(
        writer.write(answer(granted: false, at: noAt)),
        throwsException,
      );
      await expectLater(
        writer.write(
          answer(granted: true, at: noAt.add(const Duration(minutes: 1))),
        ),
        throwsException,
      );

      expect(await readByNewStore(), isFalse);
    },
  );

  test('a Yes saved after a refused No is read as yes', () async {
    account.writeFailure = Exception('offline');
    await expectLater(
      writer.write(answer(granted: false, at: noAt)),
      throwsException,
    );
    account.writeFailure = null;
    await writer.write(
      answer(granted: true, at: noAt.add(const Duration(minutes: 1))),
    );

    expect(await readByNewStore(), isTrue);
  });

  test('a Retry that saves the refused No keeps it read as no', () async {
    account.writeFailure = Exception('offline');
    await expectLater(
      writer.write(answer(granted: false, at: noAt)),
      throwsException,
    );
    account.writeFailure = null;
    await writer.write(answer(granted: false, at: noAt));

    expect(await readByNewStore(), isFalse);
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

  group('two stores of one client, the older write still pending', () {
    late MatrixAnalyticsConsentStore other;
    late Future<void> firstWrite;

    setUp(() {
      account.gateEach = true;
      other = MatrixAnalyticsConsentStore(account);
    });

    Future<void> firstPendingSecondDone(
      AnalyticsConsent first,
      AnalyticsConsent second,
    ) async {
      firstWrite = writer.write(first);
      await pumpEventQueue();
      final secondWrite = other.write(second);
      await pumpEventQueue();
      account.end(1);
      await secondWrite;
    }

    final later = noAt.add(const Duration(minutes: 1));

    test('a yes of the first store ending after the no of the second: the no '
        'is read', () async {
      await firstPendingSecondDone(
        answer(granted: true, at: noAt),
        answer(granted: false, at: later),
      );
      account.end(0);
      await firstWrite;

      expect(await readByNewStore(), isFalse);
    });

    test('a yes of the first store failing after the no of the second: the '
        'no is read', () async {
      await firstPendingSecondDone(
        answer(granted: true, at: noAt),
        answer(granted: false, at: later),
      );
      final failed = expectLater(firstWrite, throwsException);
      account.fail(0);
      await failed;

      expect(await readByNewStore(), isFalse);
    });

    test('a no of the first store failing after a newer no of the second: '
        'the newer no is read', () async {
      await firstPendingSecondDone(
        answer(granted: false, at: noAt),
        answer(granted: false, at: later),
      );
      final failed = expectLater(firstWrite, throwsException);
      account.fail(0);
      await failed;

      expect(await readByNewStore(), isFalse);
      final read = (await MatrixAnalyticsConsentStore(account).read())!;
      expect(read.at, later);
    });
  });
}
