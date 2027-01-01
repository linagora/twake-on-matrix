import 'dart:math';

import 'package:twake_chat/data/account_data/sources/account_data_write_retry.dart';

/// Time that only passes when a retry waits. [onWait] runs during each wait.
class FakeRetryTime {
  DateTime now = DateTime.utc(2026);
  final List<Duration> waits = [];
  Future<void> Function()? onWait;

  late final AccountDataWriteRetry retry = retryWith();

  AccountDataWriteRetry retryWith({Random? random}) => AccountDataWriteRetry(
    now: () => now,
    wait: wait,
    random: random ?? FixedRandom(0),
  );

  Future<void> wait(Duration delay) async {
    waits.add(delay);
    now = now.add(delay);
    await onWait?.call();
  }
}

class FixedRandom implements Random {
  FixedRandom(this.value);

  final double value;

  @override
  double nextDouble() => value;

  @override
  int nextInt(int max) => 0;

  @override
  bool nextBool() => false;
}
