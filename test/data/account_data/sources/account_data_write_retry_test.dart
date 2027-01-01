import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';

import '../../../fixtures/fake_retry_time.dart';

void main() {
  late FakeRetryTime time;
  late int attempts;

  setUp(() {
    time = FakeRetryTime();
    attempts = 0;
  });

  MatrixException refusal(MatrixError error, {int? retryAfterMs}) =>
      MatrixException.fromJson({
        'errcode': error.name,
        'retry_after_ms': ?retryAfterMs,
      });

  Future<void> Function() failing(Object error, {int times = 99}) => () async {
    if (++attempts <= times) throw error;
  };

  test('a write that succeeds runs once', () async {
    expect(await time.retry.run(() async => ++attempts), 1);
    expect(time.waits, isEmpty);
  });

  for (final error in [
    refusal(MatrixError.M_LIMIT_EXCEEDED),
    TimeoutException('write'),
    const SocketException('offline'),
    http.ClientException('closed'),
  ]) {
    test('a ${error.runtimeType} is tried again until it passes', () async {
      await time.retry.run(failing(error, times: 2));

      expect(attempts, 3);
    });
  }

  for (final error in [
    refusal(MatrixError.M_UNKNOWN_TOKEN),
    refusal(MatrixError.M_FORBIDDEN),
    const FormatException('bug'),
    StateError('bug'),
  ]) {
    test('"$error" is not tried again', () async {
      await expectLater(time.retry.run(failing(error)), throwsA(same(error)));

      expect(attempts, 1);
    });
  }

  for (final (jitter, seconds) in [
    (0.0, [1, 2, 4, 8]),
    (1.0, [0.5, 1, 2, 4]),
  ]) {
    test('the waits double, with a jitter of $jitter', () async {
      const error = SocketException('offline');
      final retry = time.retryWith(random: FixedRandom(jitter));

      await expectLater(retry.run(failing(error)), throwsA(same(error)));

      expect(attempts, 5);
      expect(time.waits.map((wait) => wait.inMilliseconds / 1000), seconds);
    });
  }

  for (final (asked, waited) in [(200, 1000), (7000, 7000), (60000, 60000)]) {
    test('a server asking for $asked ms gets $waited ms', () async {
      final error = refusal(MatrixError.M_LIMIT_EXCEEDED, retryAfterMs: asked);

      await time.retry.run(failing(error, times: 1));

      expect(time.waits, [Duration(milliseconds: waited)]);
    });
  }

  test('no attempt starts more than a minute after the first', () async {
    Future<void> slow() async {
      attempts++;
      time.now = time.now.add(const Duration(seconds: 30));
      throw TimeoutException('write');
    }

    await expectLater(time.retry.run(slow), throwsA(isA<TimeoutException>()));

    expect(attempts, 2);
  });
}
