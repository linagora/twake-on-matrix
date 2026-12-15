import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources_impl/do_not_disturb_reader.dart';

class _FakeClient extends Fake implements Client {
  final fields = <String, Object?>{};
  Object? error;
  bool isGated = false;
  final gates = <Completer<void>>[];
  final reads = <String>[];

  @override
  Future<Map<String, Object?>> getProfileField(
    String userId,
    String keyName,
  ) async {
    reads.add(userId);
    final field = fields[userId];
    final error = this.error;
    if (isGated) {
      final gate = Completer<void>();
      gates.add(gate);
      await gate.future;
    }
    if (error != null) throw error;
    if (field == null) throw _matrixError('M_NOT_FOUND');
    return {keyName: field};
  }

  void releaseNext() => gates.removeAt(0).complete();
}

class _FixedRandom implements Random {
  _FixedRandom(this.value);

  final double value;

  @override
  double nextDouble() => value;

  @override
  bool nextBool() => false;

  @override
  int nextInt(int max) => 0;
}

bool _wanted() => true;

const _alice = '@alice:server';
const _bob = '@bob:server';
const _carol = '@carol:server';
final _start = DateTime(2026, 12, 15);

MatrixException _matrixError(String errcode, {Map<String, Object?>? extra}) =>
    MatrixException.fromJson({'errcode': errcode, 'error': errcode, ...?extra});

void main() {
  late _FakeClient client;

  setUp(() => client = _FakeClient());

  test(
    'a refresh during a follow-up read gets a read that starts after it',
    () async {
      final reader = DoNotDisturbReader(client);
      client.fields[_alice] = true;
      client.isGated = true;
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      final firstRefresh = reader.isOn(
        _alice,
        refresh: true,
        isWanted: _wanted,
      );
      client.releaseNext();
      await pumpEventQueue();
      expect(client.reads, hasLength(2));

      client.fields.remove(_alice);
      final secondRefresh = reader.isOn(
        _alice,
        refresh: true,
        isWanted: _wanted,
      );
      client.releaseNext();
      await pumpEventQueue();
      expect(client.reads, hasLength(3));
      client.releaseNext();

      expect(await firstRefresh, isTrue);
      expect(await secondRefresh, isFalse);
    },
  );

  test('does not send a follow-up read that nobody wants any more', () async {
    final reader = DoNotDisturbReader(client);
    client.isGated = true;
    unawaited(reader.isOn(_alice, isWanted: _wanted));
    var isWanted = true;
    final refresh = reader.isOn(
      _alice,
      refresh: true,
      isWanted: () => isWanted,
    );

    isWanted = false;
    client.releaseNext();
    await refresh;

    expect(client.reads, hasLength(1));
  });

  test('sends a follow-up read that one caller still wants', () async {
    final reader = DoNotDisturbReader(client);
    client.isGated = true;
    unawaited(reader.isOn(_alice, isWanted: _wanted));
    unawaited(reader.isOn(_alice, refresh: true, isWanted: () => false));
    unawaited(reader.isOn(_alice, refresh: true, isWanted: _wanted));

    client.releaseNext();
    await pumpEventQueue();

    expect(client.reads, hasLength(2));
    client.releaseNext();
  });

  final unknownAnswers = <String, Exception>{
    'rate limited': _matrixError(
      'M_LIMIT_EXCEEDED',
      extra: {'retry_after_ms': 2000},
    ),
    'an unknown token': _matrixError('M_UNKNOWN_TOKEN'),
    'a soft logout': _matrixError(
      'M_UNKNOWN_TOKEN',
      extra: {'soft_logout': true},
    ),
    'a timeout': TimeoutException('no answer'),
    'no network': Exception('no network'),
    'a server error': _matrixError('M_UNKNOWN'),
  };

  for (final MapEntry(key: cause, value: error) in unknownAnswers.entries) {
    test('keeps the last known value on $cause', () async {
      final reader = DoNotDisturbReader(client);
      client.fields[_alice] = true;
      expect(await reader.isOn(_alice, isWanted: _wanted), isTrue);

      client.error = error;

      expect(
        await reader.isOn(_alice, refresh: true, isWanted: _wanted),
        isTrue,
      );
    });

    test('reads as off on $cause without a known value', () async {
      client.error = error;

      expect(
        await DoNotDisturbReader(client).isOn(_alice, isWanted: _wanted),
        isFalse,
      );
    });
  }

  test('keeps the last known value on a reply that is not an object', () async {
    final reader = DoNotDisturbReader(client);
    client.fields[_alice] = true;
    expect(await reader.isOn(_alice, isWanted: _wanted), isTrue);

    client.error = TypeError();

    expect(
      await reader.isOn(_alice, refresh: true, isWanted: _wanted),
      isTrue,
    );
  });

  test('gives up a read that gets no answer within 35 seconds', () {
    fakeAsync((async) {
      final reader = DoNotDisturbReader(
        client,
        now: async.getClock(_start).now,
      );
      client.isGated = true;
      bool? isOn;
      unawaited(
        reader.isOn(_alice, isWanted: _wanted).then((value) => isOn = value),
      );

      async.elapse(const Duration(seconds: 34));
      expect(isOn, isNull);
      async.elapse(const Duration(seconds: 1));
      expect(isOn, isFalse);

      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();
      expect(client.reads, hasLength(2));
    });
  });

  for (final errcode in ['M_NOT_FOUND', 'M_UNRECOGNIZED']) {
    test('reads as off once the server answers $errcode', () async {
      final reader = DoNotDisturbReader(client);
      client.fields[_alice] = true;
      expect(await reader.isOn(_alice, isWanted: _wanted), isTrue);

      client.error = _matrixError(errcode);

      expect(
        await reader.isOn(_alice, refresh: true, isWanted: _wanted),
        isFalse,
      );
    });
  }

  test('a rate limit holds back the reads of everyone for its delay', () {
    fakeAsync((async) {
      final reader = DoNotDisturbReader(
        client,
        now: async.getClock(_start).now,
      );
      client.error = _matrixError(
        'M_LIMIT_EXCEEDED',
        extra: {'retry_after_ms': 5000},
      );
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();
      client.error = null;
      client.fields[_bob] = true;

      bool? bobIsOn;
      unawaited(
        reader.isOn(_bob, isWanted: _wanted).then((isOn) => bobIsOn = isOn),
      );
      async.flushMicrotasks();
      expect(client.reads, [_alice]);
      expect(bobIsOn, isFalse);

      async.elapse(const Duration(seconds: 5));
      unawaited(
        reader.isOn(_bob, isWanted: _wanted).then((isOn) => bobIsOn = isOn),
      );
      async.flushMicrotasks();
      expect(client.reads, [_alice, _bob]);
      expect(bobIsOn, isTrue);
    });
  });

  test('a shorter rate limit does not end a longer one early', () {
    fakeAsync((async) {
      final reader = DoNotDisturbReader(
        client,
        now: async.getClock(_start).now,
      );
      client.isGated = true;
      client.error = _matrixError(
        'M_LIMIT_EXCEEDED',
        extra: {'retry_after_ms': 120000},
      );
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      client.error = _matrixError(
        'M_LIMIT_EXCEEDED',
        extra: {'retry_after_ms': 5000},
      );
      unawaited(reader.isOn(_bob, isWanted: _wanted));
      client.releaseNext();
      client.releaseNext();
      async.flushMicrotasks();
      client
        ..isGated = false
        ..error = null;

      async.elapse(const Duration(seconds: 5));
      unawaited(reader.isOn(_carol, isWanted: _wanted));
      async.flushMicrotasks();
      expect(client.reads, [_alice, _bob]);

      async.elapse(const Duration(seconds: 115));
      unawaited(reader.isOn(_carol, isWanted: _wanted));
      async.flushMicrotasks();
      expect(client.reads, [_alice, _bob, _carol]);
    });
  });

  test('a longer rate limit after a shorter one holds for its own delay', () {
    fakeAsync((async) {
      final reader = DoNotDisturbReader(
        client,
        now: async.getClock(_start).now,
      );
      client.error = _matrixError(
        'M_LIMIT_EXCEEDED',
        extra: {'retry_after_ms': 5000},
      );
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 5));
      client.error = _matrixError(
        'M_LIMIT_EXCEEDED',
        extra: {'retry_after_ms': 120000},
      );
      unawaited(reader.isOn(_bob, isWanted: _wanted));
      async.flushMicrotasks();
      client.error = null;

      async.elapse(const Duration(seconds: 60));
      unawaited(reader.isOn(_carol, isWanted: _wanted));
      async.flushMicrotasks();
      expect(client.reads, [_alice, _bob]);
    });
  });

  test('waits the delay of a rate limit before the next recheck', () {
    fakeAsync((async) {
      final reader = DoNotDisturbReader(
        client,
        now: async.getClock(_start).now,
        random: _FixedRandom(0),
      );
      client.error = _matrixError(
        'M_LIMIT_EXCEEDED',
        extra: {'retry_after_ms': 120000},
      );
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();

      expect(reader.recheckDelay(0), const Duration(minutes: 2));
      async.elapse(const Duration(minutes: 2));
      expect(reader.recheckDelay(0), const Duration(seconds: 30));
    });
  });

  test('jitters a recheck on top of the delay of a rate limit', () {
    fakeAsync((async) {
      final reader = DoNotDisturbReader(
        client,
        now: async.getClock(_start).now,
        random: _FixedRandom(0.5),
      );
      client.error = _matrixError(
        'M_LIMIT_EXCEEDED',
        extra: {'retry_after_ms': 120000},
      );
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();

      expect(
        reader.recheckDelay(0),
        const Duration(minutes: 2, milliseconds: 7500),
      );
    });
  });

  test('delays a recheck past a rate limit with jitter while it holds', () {
    fakeAsync((async) {
      final reader = DoNotDisturbReader(
        client,
        now: async.getClock(_start).now,
        random: _FixedRandom(0.5),
      );
      expect(reader.delayPastHold(0), isNull);
      client.error = _matrixError(
        'M_LIMIT_EXCEEDED',
        extra: {'retry_after_ms': 60000},
      );
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();

      async.elapse(const Duration(seconds: 10));
      expect(
        reader.delayPastHold(0),
        const Duration(seconds: 50, milliseconds: 7500),
      );
      async.elapse(const Duration(seconds: 50));
      expect(reader.delayPastHold(0), isNull);
    });
  });

  test('holds back the reads for 30 seconds on a rate limit without delay', () {
    fakeAsync((async) {
      final reader = DoNotDisturbReader(
        client,
        now: async.getClock(_start).now,
      );
      client.error = _matrixError('M_LIMIT_EXCEEDED');
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();
      client.error = null;

      async.elapse(const Duration(seconds: 29));
      unawaited(reader.isOn(_bob, isWanted: _wanted));
      async.flushMicrotasks();
      expect(client.reads, [_alice]);

      async.elapse(const Duration(seconds: 1));
      unawaited(reader.isOn(_bob, isWanted: _wanted));
      async.flushMicrotasks();
      expect(client.reads, [_alice, _bob]);
    });
  });

  test('backs off exponentially up to a cap', () {
    final reader = DoNotDisturbReader(client, random: _FixedRandom(0));

    expect(
      [for (var i = 0; i < 6; i++) reader.recheckDelay(i)],
      const [
        Duration(seconds: 30),
        Duration(minutes: 1),
        Duration(minutes: 2),
        Duration(minutes: 4),
        Duration(minutes: 5),
        Duration(minutes: 5),
      ],
    );
  });

  test('jitters a recheck down to half of its delay', () {
    final reader = DoNotDisturbReader(client, random: _FixedRandom(0.5));

    expect(reader.recheckDelay(1), const Duration(seconds: 45));
  });

  test('keeps an answer for the cache time only', () {
    fakeAsync((async) {
      final reader = DoNotDisturbReader(
        client,
        now: async.getClock(_start).now,
      );
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();

      async.elapse(const Duration(seconds: 9));
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();
      expect(client.reads, hasLength(1));

      async.elapse(const Duration(seconds: 1));
      unawaited(reader.isOn(_alice, isWanted: _wanted));
      async.flushMicrotasks();
      expect(client.reads, hasLength(2));
    });
  });
}
