import 'dart:math';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/rate_limit_delay_extension.dart';
import 'package:twake_chat/utils/offline_failure.dart';

/// Runs an account data write again when it failed for a reason that can pass:
/// a rate limit, a timeout or a lost connection. Any other failure, and the
/// last one, goes to the caller.
///
/// The write must read the content again at each run, so that it never puts
/// back an older one.
class AccountDataWriteRetry {
  AccountDataWriteRetry({
    this.maxAttempts = 5,
    this.firstDelay = const Duration(seconds: 1),
    this.maxDuration = const Duration(seconds: 60),
    DateTime Function() now = DateTime.now,
    Future<void> Function(Duration delay)? wait,
    Random? random,
  }) : _now = now,
       _wait = wait ?? Future<void>.delayed,
       _random = random ?? Random();

  final int maxAttempts;
  final Duration firstDelay;

  /// No run starts later than this after the first one. A server that asks
  /// for a longer wait is not retried: the caller holds a queue meanwhile.
  final Duration maxDuration;

  final DateTime Function() _now;
  final Future<void> Function(Duration delay) _wait;
  final Random _random;

  /// [onRetry] is called before each wait.
  Future<T> run<T>(
    Future<T> Function() write, {
    void Function()? onRetry,
  }) async {
    final lastStart = _now().add(maxDuration);
    for (var attempt = 1; ; attempt++) {
      try {
        return await write();
      } on Exception catch (exception) {
        if (attempt >= maxAttempts || !_canPass(exception)) rethrow;
        final delay = _delayAfter(exception, attempt);
        if (_now().add(delay).isAfter(lastStart)) rethrow;
        onRetry?.call();
        await _wait(delay);
      }
    }
  }

  bool _canPass(Exception exception) =>
      isOfflineFailure(exception) ||
      exception is MatrixException &&
          exception.error == MatrixError.M_LIMIT_EXCEEDED;

  /// Never shorter than the wait the server asked for.
  Duration _delayAfter(Exception exception, int attempt) {
    final backoff =
        firstDelay * pow(2, attempt - 1) * (1 - _random.nextDouble() / 2);
    final asked = exception is MatrixException
        ? exception.rateLimitDelay
        : null;
    return asked != null && asked > backoff ? asked : backoff;
  }
}
