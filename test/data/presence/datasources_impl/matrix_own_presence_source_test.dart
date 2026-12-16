import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/presence/datasources_impl/matrix_own_presence_source.dart';

class _FakeClient extends Fake implements Client {
  Object? field;
  Object? fieldReadError;
  Object? fieldWriteError;
  Completer<void>? fieldWriteGate;
  PushRuleSet? pushRules = PushRuleSet();
  Object? presenceReadError;
  final presenceWriteErrors = <Exception>[];
  String? statusMsg = 'In a meeting';
  Completer<void>? fieldReadGate;
  Completer<void>? presenceReadGate;
  bool isLoggedIn = true;
  final writes = <String>[];
  int fieldReads = 0;
  int presenceReads = 0;
  int presenceWrites = 0;

  @override
  Future<void>? accountDataLoading = Future.value();

  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();

  @override
  bool allPushNotificationsMuted = false;

  @override
  PushRuleSet? get globalPushRules => pushRules;

  @override
  String? get userID => _me;

  @override
  bool isLogged() => isLoggedIn;

  void _failWhenLoggedOut() {
    if (!isLoggedIn) throw TypeError();
  }

  @override
  Future<Map<String, Object?>> getProfileField(
    String userId,
    String keyName,
  ) async {
    _failWhenLoggedOut();
    fieldReads++;
    await fieldReadGate?.future;
    final error = fieldReadError;
    if (error != null) throw error;
    final field = this.field;
    if (field == null) throw _matrixError('M_NOT_FOUND');
    return {keyName: field};
  }

  @override
  Future<Map<String, Object?>> setProfileField(
    String userId,
    String keyName,
    Map<String, Object?> body,
  ) async {
    _failWhenLoggedOut();
    writes.add('set $userId $keyName $body');
    await fieldWriteGate?.future;
    final error = fieldWriteError;
    if (error != null) throw error;
    field = body[keyName];
    return {};
  }

  @override
  Future<Map<String, Object?>> deleteProfileField(
    String userId,
    String keyName,
  ) async {
    _failWhenLoggedOut();
    writes.add('delete $userId $keyName');
    await fieldWriteGate?.future;
    final error = fieldWriteError;
    if (error != null) throw error;
    field = null;
    return {};
  }

  @override
  Future<GetPresenceResponse> getPresence(String userId) async {
    _failWhenLoggedOut();
    presenceReads++;
    final statusMsg = this.statusMsg;
    await presenceReadGate?.future;
    final error = presenceReadError;
    if (error != null) throw error;
    return GetPresenceResponse(
      presence: PresenceType.online,
      statusMsg: statusMsg,
    );
  }

  @override
  Future<void> setPresence(
    String userId,
    PresenceType presence, {
    String? statusMsg,
  }) async {
    _failWhenLoggedOut();
    presenceWrites++;
    if (presenceWriteErrors.isNotEmpty) throw presenceWriteErrors.removeAt(0);
    writes.add('presence $userId ${presence.name} $statusMsg');
    this.statusMsg = statusMsg;
  }
}

class _NoJitter implements Random {
  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;

  @override
  int nextInt(int max) => 0;
}

class _FixedRandom extends _NoJitter {
  _FixedRandom(this.value);

  final double value;

  @override
  double nextDouble() => value;
}

const _me = '@me:server';
const _field = 'app.twake.chat.do_not_disturb';

MatrixException _matrixError(String errcode, {Map<String, Object?>? extra}) =>
    MatrixException.fromJson({'errcode': errcode, 'error': errcode, ...?extra});

final _unknownFieldStates = <String, Exception>{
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
};

void main() {
  late _FakeClient client;
  late MatrixOwnPresenceSource datasource;

  setUp(() {
    client = _FakeClient();
    datasource = MatrixOwnPresenceSource(client, _NoJitter());
  });

  group('watchDoNotDisturbRule', () {
    test('emits once the stored account data is loaded', () async {
      final loaded = Completer<void>();
      client.accountDataLoading = loaded.future;
      var emitted = 0;
      final rule = datasource.watchDoNotDisturbRule().listen((_) => emitted++);
      addTearDown(rule.cancel);
      await pumpEventQueue();
      expect(emitted, 0);

      loaded.complete();
      await pumpEventQueue();

      expect(emitted, 1);
    });

    test(
      'emits on each push rule change and not on other account data',
      () async {
        var emitted = 0;
        final rule = datasource.watchDoNotDisturbRule().listen(
          (_) => emitted++,
        );
        addTearDown(rule.cancel);
        await pumpEventQueue();

        client.onAccountData.add(
          BasicEvent(type: EventTypes.PushRules, content: {}),
        );
        client.onAccountData.add(BasicEvent(type: 'm.direct', content: {}));
        client.onAccountData.add(
          BasicEvent(type: EventTypes.PushRules, content: {}),
        );
        await pumpEventQueue();

        expect(emitted, 3);
      },
    );

    test('emits nothing once cancelled while the account data loads', () async {
      final loaded = Completer<void>();
      client.accountDataLoading = loaded.future;
      var emitted = 0;
      final rule = datasource.watchDoNotDisturbRule().listen((_) => emitted++);
      await pumpEventQueue();

      await rule.cancel();
      loaded.complete();
      await pumpEventQueue();

      expect(emitted, 0);
    });

    test('passes on a failed load of the account data', () async {
      client.accountDataLoading = Future.error(Exception('database closed'));

      await expectLater(
        datasource.watchDoNotDisturbRule(),
        emitsError(isA<Exception>()),
      );
    });
  });

  group('publishDoNotDisturb', () {
    test(
      'muted sets the field, then unavailable with the status kept',
      () async {
        client.allPushNotificationsMuted = true;

        await datasource.publishDoNotDisturb();

        expect(client.writes, [
          'set $_me $_field {$_field: true}',
          'presence $_me unavailable In a meeting',
        ]);
      },
    );

    test(
      'unmuted deletes a set field, then online with the status kept',
      () async {
        client.field = true;

        await datasource.publishDoNotDisturb();

        expect(client.writes, [
          'delete $_me $_field',
          'presence $_me online In a meeting',
        ]);
      },
    );

    for (final muted in [true, false]) {
      test(
        'writes nothing when the field follows the rule (muted: $muted)',
        () async {
          client.allPushNotificationsMuted = muted;
          client.field = muted ? true : null;

          await datasource.publishDoNotDisturb();

          expect(client.writes, isEmpty);
        },
      );
    }

    test('repairs a field left on by a failed delete', () async {
      client.field = true;
      client.fieldWriteError = Exception('no network');
      await datasource.publishDoNotDisturb();

      client.fieldWriteError = null;
      await datasource.publishDoNotDisturb();

      expect(client.writes, [
        'delete $_me $_field',
        'presence $_me online In a meeting',
        'delete $_me $_field',
        'presence $_me online In a meeting',
      ]);
    });

    test('muted on a server without profile fields sets unavailable', () async {
      client.allPushNotificationsMuted = true;
      client.fieldReadError = _matrixError('M_UNRECOGNIZED');

      await datasource.publishDoNotDisturb();

      expect(client.writes, ['presence $_me unavailable In a meeting']);
    });

    test('unmuted on a server without profile fields writes nothing', () async {
      client.fieldReadError = _matrixError('M_UNRECOGNIZED');

      await datasource.publishDoNotDisturb();

      expect(client.writes, isEmpty);
    });

    for (final MapEntry(key: cause, value: error)
        in _unknownFieldStates.entries) {
      for (final muted in [true, false]) {
        test('writes nothing when the field read fails on $cause '
            '(muted: $muted)', () async {
          client.allPushNotificationsMuted = muted;
          client.fieldReadError = error;

          await datasource.publishDoNotDisturb();

          expect(client.writes, isEmpty);
        });
      }
    }

    test('retries the presence once the field is written', () {
      fakeAsync((async) {
        final datasource = MatrixOwnPresenceSource(client, _NoJitter());
        client.allPushNotificationsMuted = true;
        client.presenceWriteErrors.add(Exception('no network'));

        unawaited(datasource.publishDoNotDisturb());
        async.elapse(const Duration(seconds: 2));

        expect(client.writes, [
          'set $_me $_field {$_field: true}',
          'presence $_me unavailable In a meeting',
        ]);
      });
    });

    test('backs off between presence retries and gives up after three', () {
      fakeAsync((async) {
        final datasource = MatrixOwnPresenceSource(client, _NoJitter());
        client.allPushNotificationsMuted = true;
        client.presenceWriteErrors.addAll([
          Exception('no network'),
          Exception('no network'),
          Exception('no network'),
        ]);
        unawaited(datasource.publishDoNotDisturb());
        async.flushMicrotasks();
        expect(client.presenceWrites, 1);

        async.elapse(const Duration(seconds: 2));
        expect(client.presenceWrites, 2);
        async.elapse(const Duration(seconds: 3));
        expect(client.presenceWrites, 2);
        async.elapse(const Duration(seconds: 1));
        expect(client.presenceWrites, 3);
        async.elapse(const Duration(minutes: 1));

        expect(client.presenceWrites, 3);
      });
    });

    test('writes the presence it owes at the next publish', () {
      fakeAsync((async) {
        final datasource = MatrixOwnPresenceSource(client, _NoJitter());
        client.allPushNotificationsMuted = true;
        client.presenceWriteErrors.addAll([
          Exception('no network'),
          Exception('no network'),
          Exception('no network'),
        ]);
        unawaited(datasource.publishDoNotDisturb());
        async.elapse(const Duration(minutes: 1));

        unawaited(datasource.publishDoNotDisturb());
        async.flushMicrotasks();

        expect(client.writes, [
          'set $_me $_field {$_field: true}',
          'presence $_me unavailable In a meeting',
        ]);
      });
    });

    for (final (random, delay) in [
      (0.5, const Duration(milliseconds: 1500)),
      (1.0, const Duration(seconds: 1)),
    ]) {
      test('takes up to half of the backoff off with a random of $random', () {
        fakeAsync((async) {
          final datasource = MatrixOwnPresenceSource(
            client,
            _FixedRandom(random),
          );
          client.allPushNotificationsMuted = true;
          client.presenceWriteErrors.add(Exception('no network'));
          unawaited(datasource.publishDoNotDisturb());
          async.flushMicrotasks();

          async.elapse(delay - const Duration(milliseconds: 1));
          expect(client.presenceWrites, 1);
          async.elapse(const Duration(milliseconds: 1));

          expect(client.presenceWrites, 2);
        });
      });
    }

    test('waits the delay of a rate limited presence write', () {
      fakeAsync((async) {
        final datasource = MatrixOwnPresenceSource(client, _NoJitter());
        client.allPushNotificationsMuted = true;
        client.presenceWriteErrors.add(
          _matrixError('M_LIMIT_EXCEEDED', extra: {'retry_after_ms': 10000}),
        );
        unawaited(datasource.publishDoNotDisturb());
        async.flushMicrotasks();

        async.elapse(const Duration(milliseconds: 9999));
        expect(client.presenceWrites, 1);
        async.elapse(const Duration(milliseconds: 1));

        expect(client.presenceWrites, 2);
      });
    });

    test('does not retry a presence write refused for the token', () async {
      client.allPushNotificationsMuted = true;
      client.presenceWriteErrors.add(_matrixError('M_UNKNOWN_TOKEN'));

      await datasource.publishDoNotDisturb();

      expect(client.presenceWrites, 1);
    });

    test('does nothing for a logged out account', () async {
      client.allPushNotificationsMuted = true;
      client.isLoggedIn = false;

      await datasource.publishDoNotDisturb();

      expect(client.fieldReads, 0);
      expect(client.writes, isEmpty);
    });

    test('a publish asked while one is held runs after it', () async {
      client.fieldReadGate = Completer<void>();
      unawaited(datasource.publishDoNotDisturb());
      final second = datasource.publishDoNotDisturb();
      await pumpEventQueue();
      expect(client.fieldReads, 1);

      client.allPushNotificationsMuted = true;
      client.fieldReadGate!.complete();
      await second;

      expect(client.fieldReads, 2);
      expect(client.writes, [
        'set $_me $_field {$_field: true}',
        'presence $_me unavailable In a meeting',
      ]);
    });
  });

  group('malformed replies', () {
    test('a profile read that is not an object writes nothing', () async {
      client.allPushNotificationsMuted = true;
      client.fieldReadError = TypeError();

      await datasource.publishDoNotDisturb();

      expect(client.writes, isEmpty);
    });

    test('a presence reply that is not an object writes no presence', () async {
      client.allPushNotificationsMuted = true;
      client.presenceReadError = TypeError();

      await datasource.publishDoNotDisturb();

      expect(client.presenceReads, 1);
      expect(client.presenceWrites, 0);
    });

    test('a field write reply that is not an object still writes the '
        'presence', () async {
      client.allPushNotificationsMuted = true;
      client.fieldWriteError = TypeError();

      await datasource.publishDoNotDisturb();

      expect(client.writes, [
        'set $_me $_field {$_field: true}',
        'presence $_me unavailable In a meeting',
      ]);
    });
  });

  group('rule read', () {
    test('nothing is published before the push rules are known', () async {
      client.pushRules = null;
      client.field = true;

      await datasource.publishDoNotDisturb();

      expect(client.fieldReads, 0);
      expect(client.writes, isEmpty);
    });

    test('a mute that lands while the field is read keeps the field', () async {
      client.field = true;
      client.fieldReadGate = Completer<void>();
      final publishing = datasource.publishDoNotDisturb();
      await pumpEventQueue();

      client.allPushNotificationsMuted = true;
      client.fieldReadGate!.complete();
      await publishing;

      expect(client.writes, isEmpty);
    });
  });

  group('rule change during the field write', () {
    test(
      'writes the field again for the new rule before the presence',
      () async {
        client.field = true;
        client.fieldWriteGate = Completer<void>();
        final publishing = datasource.publishDoNotDisturb();
        await pumpEventQueue();

        client.allPushNotificationsMuted = true;
        client.fieldWriteGate!.complete();
        await publishing;

        expect(client.writes, [
          'delete $_me $_field',
          'set $_me $_field {$_field: true}',
          'presence $_me unavailable In a meeting',
        ]);
      },
    );
  });

  group('request deadline', () {
    test('a field read that gets no answer within 35 seconds is given up', () {
      fakeAsync((async) {
        client.allPushNotificationsMuted = true;
        client.fieldReadGate = Completer<void>();
        var done = false;
        datasource.publishDoNotDisturb().whenComplete(() => done = true);

        async.elapse(const Duration(seconds: 36));

        expect(done, isTrue);
        expect(client.writes, isEmpty);
      });
    });

    test('a field write that gets no answer within 35 seconds is given up '
        'and the presence is written', () {
      fakeAsync((async) {
        client.allPushNotificationsMuted = true;
        client.fieldWriteGate = Completer<void>();
        var done = false;
        datasource.publishDoNotDisturb().whenComplete(() => done = true);

        async.elapse(const Duration(seconds: 36));

        expect(done, isTrue);
        expect(client.writes.last, 'presence $_me unavailable In a meeting');
      });
    });

    test(
      'a presence read that gets no answer within 35 seconds is retried',
      () {
        fakeAsync((async) {
          client.allPushNotificationsMuted = true;
          client.presenceReadGate = Completer<void>();
          var done = false;
          datasource.publishDoNotDisturb().whenComplete(() => done = true);

          async.elapse(const Duration(minutes: 5));

          expect(done, isTrue);
          expect(client.presenceReads, 3);
          expect(client.presenceWrites, 0);
        });
      },
    );
  });

  group('two sources of one client', () {
    test('a status written by the newer source is not overwritten', () async {
      client.allPushNotificationsMuted = true;
      client.statusMsg = null;
      client.presenceReadGate = Completer<void>();
      final older = datasource.publishDoNotDisturb();
      await pumpEventQueue();

      final newer = MatrixOwnPresenceSource(client, _NoJitter());
      final status = newer.publishStatusMessage('Focus');
      await pumpEventQueue();
      client.presenceReadGate!.complete();
      await Future.wait([older, status]);

      expect(client.writes.last, 'presence $_me unavailable Focus');
    });
  });

  group('publishStatusMessage', () {
    for (final (muted, presence) in [
      (true, 'unavailable'),
      (false, 'online'),
    ]) {
      test('writes the status with $presence (muted: $muted)', () async {
        client.allPushNotificationsMuted = muted;

        await datasource.publishStatusMessage('Focus');

        expect(client.writes, ['presence $_me $presence Focus']);
      });
    }

    test(
      'waits for the stored account data before it picks the presence',
      () async {
        final loaded = Completer<void>();
        client.accountDataLoading = loaded.future;
        final publishing = datasource.publishStatusMessage('Focus');
        await pumpEventQueue();
        expect(client.writes, isEmpty);

        client.allPushNotificationsMuted = true;
        loaded.complete();
        await publishing;

        expect(client.writes, ['presence $_me unavailable Focus']);
      },
    );

    test('is not overwritten by a publish that read the old status', () async {
      client.allPushNotificationsMuted = true;
      client.statusMsg = null;
      client.presenceReadGate = Completer<void>();
      final publishing = datasource.publishDoNotDisturb();
      await pumpEventQueue();

      final status = datasource.publishStatusMessage('Focus');
      await pumpEventQueue();
      client.presenceReadGate!.complete();
      await Future.wait([publishing, status]);

      expect(client.writes.last, 'presence $_me unavailable Focus');
    });

    test(
      'a failed status write reaches the caller and frees the queue',
      () async {
        client.presenceWriteErrors.add(Exception('no network'));

        await expectLater(
          datasource.publishStatusMessage('Focus'),
          throwsA(isA<Exception>()),
        );
        await datasource.publishStatusMessage('Focus');

        expect(client.writes, ['presence $_me online Focus']);
      },
    );
  });

  group('logout', () {
    test('while the field is read writes nothing', () async {
      client.allPushNotificationsMuted = true;
      client.fieldReadGate = Completer<void>();
      final publishing = datasource.publishDoNotDisturb();
      await pumpEventQueue();

      client.isLoggedIn = false;
      client.fieldReadGate!.complete();
      await publishing;

      expect(client.writes, isEmpty);
    });

    test('while the own presence is read writes no presence', () async {
      client.allPushNotificationsMuted = true;
      client.presenceReadGate = Completer<void>();
      final publishing = datasource.publishDoNotDisturb();
      await pumpEventQueue();

      client.isLoggedIn = false;
      client.presenceReadGate!.complete();
      await publishing;

      expect(client.writes, ['set $_me $_field {$_field: true}']);
      expect(client.presenceWrites, 0);
    });

    test('during the delay before a presence retry stops the retries', () {
      fakeAsync((async) {
        final datasource = MatrixOwnPresenceSource(client, _NoJitter());
        client.allPushNotificationsMuted = true;
        client.presenceWriteErrors.add(Exception('no network'));
        Object? error;
        datasource.publishDoNotDisturb().catchError((Object e) => error = e);
        async.flushMicrotasks();

        client.isLoggedIn = false;
        async.elapse(const Duration(minutes: 1));

        expect(error, isNull);
        expect(client.presenceWrites, 1);
      });
    });

    test('while the account data loads writes no status', () async {
      final loaded = Completer<void>();
      client.accountDataLoading = loaded.future;
      final publishing = datasource.publishStatusMessage('Focus');
      await pumpEventQueue();

      client.isLoggedIn = false;
      loaded.complete();
      await publishing;

      expect(client.writes, isEmpty);
    });
  });

  group('write failures', () {
    final causes = <String, Exception>{
      'an unknown token': _matrixError('M_UNKNOWN_TOKEN'),
      'a soft logout': _matrixError(
        'M_UNKNOWN_TOKEN',
        extra: {'soft_logout': true},
      ),
      'a rate limit': _matrixError(
        'M_LIMIT_EXCEEDED',
        extra: {'retry_after_ms': 2000},
      ),
      'a timeout': TimeoutException('no answer'),
    };

    for (final MapEntry(key: cause, value: error) in causes.entries) {
      for (final muted in [true, false]) {
        test('a field write failing on $cause (muted: $muted) still writes '
            'the presence and is repaired at the next publish', () async {
          client.allPushNotificationsMuted = muted;
          client.field = muted ? null : true;
          client.fieldWriteError = error;
          await datasource.publishDoNotDisturb();

          client.fieldWriteError = null;
          await datasource.publishDoNotDisturb();

          final fieldWrite = muted
              ? 'set $_me $_field {$_field: true}'
              : 'delete $_me $_field';
          final presence = muted ? 'unavailable' : 'online';
          expect(client.writes, [
            fieldWrite,
            'presence $_me $presence In a meeting',
            fieldWrite,
            'presence $_me $presence In a meeting',
          ]);
        });
      }
    }

    for (final cause in ['an unknown token', 'a soft logout']) {
      test('a presence write failing on $cause is not retried', () {
        fakeAsync((async) {
          final datasource = MatrixOwnPresenceSource(client, _NoJitter());
          client.allPushNotificationsMuted = true;
          client.presenceWriteErrors.add(causes[cause]!);
          unawaited(datasource.publishDoNotDisturb());
          async.elapse(const Duration(minutes: 1));

          expect(client.presenceWrites, 1);
        });
      });
    }

    final retried = <String, (Exception, Duration)>{
      'a rate limit with its delay': (
        _matrixError('M_LIMIT_EXCEEDED', extra: {'retry_after_ms': 5000}),
        const Duration(seconds: 5),
      ),
      'a rate limit with an hour of delay': (
        _matrixError('M_LIMIT_EXCEEDED', extra: {'retry_after_ms': 3600000}),
        const Duration(seconds: 30),
      ),
      'a rate limit without delay': (
        _matrixError('M_LIMIT_EXCEEDED'),
        const Duration(seconds: 2),
      ),
      'a timeout': (TimeoutException('no answer'), const Duration(seconds: 2)),
    };
    for (final MapEntry(key: cause, value: (error, delay)) in retried.entries) {
      test('a presence write failing on $cause is retried after $delay', () {
        fakeAsync((async) {
          final datasource = MatrixOwnPresenceSource(client, _NoJitter());
          client.allPushNotificationsMuted = true;
          client.presenceWriteErrors.add(error);
          unawaited(datasource.publishDoNotDisturb());
          async.flushMicrotasks();

          async.elapse(delay - const Duration(milliseconds: 1));
          expect(client.presenceWrites, 1);
          async.elapse(const Duration(milliseconds: 1));

          expect(client.presenceWrites, 2);
          expect(client.writes.last, 'presence $_me unavailable In a meeting');
        });
      });
    }

    test('logs the first unexpected failed presence write as an error, '
        'the retries as warnings', () {
      fakeAsync((async) {
        final datasource = MatrixOwnPresenceSource(client, _NoJitter());
        client.allPushNotificationsMuted = true;
        client.presenceWriteErrors.addAll([
          Exception('server bug'),
          Exception('server bug'),
          Exception('server bug'),
        ]);
        Logs().outputEvents.clear();
        unawaited(datasource.publishDoNotDisturb());
        async.elapse(const Duration(minutes: 1));

        expect(
          Logs().outputEvents
              .where((event) => event.title.contains('presence'))
              .map((event) => event.level),
          [Level.error, Level.warning, Level.warning],
        );
      });
    });

    final expected = <String, Exception>{
      ...causes,
      'no connection': const SocketException('no route'),
    };
    for (final MapEntry(key: cause, value: error) in expected.entries) {
      test('logs a presence write failing on $cause as a warning', () {
        fakeAsync((async) {
          final datasource = MatrixOwnPresenceSource(client, _NoJitter());
          client.allPushNotificationsMuted = true;
          client.presenceWriteErrors.addAll([error, error, error]);
          Logs().outputEvents.clear();
          unawaited(datasource.publishDoNotDisturb());
          async.elapse(const Duration(minutes: 1));

          final levels = Logs().outputEvents
              .where((event) => event.title.contains('presence'))
              .map((event) => event.level);
          expect(levels, isNotEmpty);
          expect(levels, everyElement(Level.warning));
        });
      });
    }
  });
}
