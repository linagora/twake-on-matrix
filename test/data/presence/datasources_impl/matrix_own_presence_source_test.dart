import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/presence/datasources_impl/matrix_own_presence_source.dart';
import 'package:twake_chat/data/presence/datasources_impl/status_preset_store.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';

class _InstantDatabase extends Fake implements DatabaseApi {
  @override
  Future<void> transaction(Future<void> Function() action) => action();
}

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
  final CachedStreamController<SyncUpdate> onSync = CachedStreamController();

  @override
  final Map<String, BasicEvent> accountData = {};

  @override
  final DatabaseApi database = _InstantDatabase();

  @override
  Future<void> handleSync(SyncUpdate sync, {Direction? direction}) async {
    for (final event in sync.accountData ?? <BasicEvent>[]) {
      accountData[event.type] = event;
      onAccountData.add(event);
    }
  }

  bool isMuted = false;
  void Function()? onMuteRead;
  Completer<void>? ruleGate;
  Completer<void>? presenceWriteGate;

  @override
  bool get allPushNotificationsMuted {
    onMuteRead?.call();
    return isMuted;
  }

  set allPushNotificationsMuted(bool isMuted) => this.isMuted = isMuted;

  @override
  final CachedStreamController<CachedPresence> onPresenceChanged =
      CachedStreamController();

  @override
  PushRuleSet? get globalPushRules => pushRules;

  String? userId = _me;

  @override
  String? get userID => userId;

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

  Exception? ruleError;

  @override
  Future<void> setMuteAllPushNotifications(bool muted) async {
    await ruleGate?.future;
    final error = ruleError;
    if (error != null) throw error;
    writes.add('rule $muted');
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
    await presenceWriteGate?.future;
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

class _KeptPresets extends StatusPresetStore {
  const _KeptPresets(this.preset);

  final StatusPreset preset;

  @override
  Future<StatusPreset> read(_) async => preset;
}

const _me = '@me:server';
const _justBefore = Duration(milliseconds: 1);
const _deadline = Duration(seconds: 35);
const _field = 'app.twake.chat.do_not_disturb';

Future<void> _sync(
  _FakeClient client, {
  bool? isOn,
  String nextBatch = 'next',
}) async {
  if (isOn != null) {
    client.isMuted = isOn;
    _changePushRules(client);
  }
  client.onSync.add(SyncUpdate(nextBatch: nextBatch));
  await pumpEventQueue();
}

void _changePushRules(_FakeClient client) {
  final event = BasicEvent(type: EventTypes.PushRules, content: {});
  client.accountData[event.type] = event;
  client.onAccountData.add(event);
}

OwnStatus _status(StatusPreset preset, String? message) =>
    OwnStatus(preset: preset, message: message);

final _noDelayLimit = _matrixError('M_LIMIT_EXCEEDED');

MatrixException _rateLimit(int retryAfterMs) =>
    _matrixError('M_LIMIT_EXCEEDED', extra: {'retry_after_ms': retryAfterMs});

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

  TestWidgetsFlutterBinding.ensureInitialized();

  OwnStatusPublishResult? Function() publishBehindRateLimit(FakeAsync async) {
    client.presenceWriteErrors.add(_rateLimit(30000));
    OwnStatusPublishResult? result;
    datasource
        .publishStatus(_status(StatusPreset.available, 'Old'))
        .then((sent) => result = sent);
    async.flushMicrotasks();
    return () => result;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _FakeClient();
    datasource = MatrixOwnPresenceSource(
      client,
      _NoJitter(),
      const StatusPresetStore(),
    );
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

  group('watchDoNotDisturb', () {
    test('gives the rule once loaded and then each change of it', () async {
      final values = <bool>[];
      final rule = datasource.watchDoNotDisturb().listen(values.add);
      addTearDown(rule.cancel);
      for (final muted in [true, true, false]) {
        await pumpEventQueue();
        client.allPushNotificationsMuted = muted;
        _changePushRules(client);
      }
      await pumpEventQueue();

      expect(values, [false, true, false]);
    });
  });

  group('watchOwnStatusChanges', () {
    test('tells a later rule change and an own presence, not the first load '
        'nor another user', () async {
      var changes = 0;
      final watch = datasource.watchOwnStatusChanges().listen((_) => changes++);
      addTearDown(watch.cancel);
      await pumpEventQueue();
      expect(changes, 0);

      client.onAccountData.add(
        BasicEvent(type: EventTypes.PushRules, content: {}),
      );
      client.onPresenceChanged.add(
        CachedPresence(PresenceType.online, null, 'Hi', true, '@other:server'),
      );
      await pumpEventQueue();
      expect(changes, 1);

      client.onPresenceChanged.add(
        CachedPresence(PresenceType.unavailable, null, 'Focus', true, _me),
      );
      await pumpEventQueue();

      expect(changes, 2);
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

    test(
      'copies the presence of the preset kept by the store it is given',
      () async {
        client.field = true;
        final datasource = MatrixOwnPresenceSource(
          client,
          _NoJitter(),
          const _KeptPresets(StatusPreset.away),
        );

        await datasource.publishDoNotDisturb();

        expect(client.writes.last, 'presence $_me unavailable In a meeting');
      },
    );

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
        final datasource = MatrixOwnPresenceSource(
          client,
          _NoJitter(),
          const StatusPresetStore(),
        );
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
        final datasource = MatrixOwnPresenceSource(
          client,
          _NoJitter(),
          const StatusPresetStore(),
        );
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
        final datasource = MatrixOwnPresenceSource(
          client,
          _NoJitter(),
          const StatusPresetStore(),
        );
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
            const StatusPresetStore(),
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
        final datasource = MatrixOwnPresenceSource(
          client,
          _NoJitter(),
          const StatusPresetStore(),
        );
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

  group('own status deadline', () {
    final unanswered =
        <(String, void Function(), Future<Object?> Function(), Matcher)>[
          (
            'a status read',
            () => client
              ..accountDataLoading = Future.value()
              ..presenceReadGate = Completer<void>(),
            () => datasource.readStatusMessage(),
            isA<OwnStatusReadException>(),
          ),
          (
            'a status read whose account data never loads',
            () => client.accountDataLoading = Completer<void>().future,
            () => datasource.readStatusMessage(),
            isA<OwnStatusReadException>(),
          ),
          (
            'a rule write',
            () => client.ruleGate = Completer<void>(),
            () => datasource.setDoNotDisturb(true),
            isA<DoNotDisturbRuleException>(),
          ),
          (
            'a status write',
            () => client.presenceWriteGate = Completer<void>(),
            () => datasource.publishStatus(_status(StatusPreset.away, 'Focus')),
            isA<OwnStatusPublishException>(),
          ),
          (
            'the rule watch whose account data never loads',
            () => client.accountDataLoading = Completer<void>().future,
            () => _firstError(datasource.watchDoNotDisturb()),
            isA<TimeoutException>(),
          ),
        ];
    for (final (name, arrange, call, failure) in unanswered) {
      test('$name fails after 35 seconds without an answer', () {
        fakeAsync((async) {
          arrange();
          Object? error;
          call().then<void>((_) {}, onError: (Object e) => error = e);
          async.elapse(_deadline - _justBefore);
          expect(error, isNull);

          async.elapse(_justBefore * 2);

          expect(error, failure);
        });
      });
    }
  });

  group('each server failure on an own status call', () {
    final failures = <(String, Exception)>[
      ('an unknown token', _matrixError('M_UNKNOWN_TOKEN')),
      (
        'a soft logout',
        _matrixError('M_UNKNOWN_TOKEN', extra: {'soft_logout': true}),
      ),
      ('a server error', _matrixError('M_UNKNOWN')),
      ('a timeout', TimeoutException('no answer')),
      ('no network', const SocketException('offline')),
    ];
    final calls =
        <
          (
            String,
            void Function(Exception),
            Future<Object?> Function(),
            Matcher,
          )
        >[
          (
            'a status read',
            (error) => client.presenceReadError = error,
            () => datasource.readStatusMessage(),
            isA<OwnStatusReadException>(),
          ),
          (
            'a rule write',
            (error) => client.ruleError = error,
            () => datasource.setDoNotDisturb(true),
            isA<DoNotDisturbRuleException>(),
          ),
          (
            'a status write',
            (error) => client.presenceWriteErrors.add(error),
            () => datasource.publishStatus(_status(StatusPreset.away, 'F')),
            isA<OwnStatusPublishException>(),
          ),
        ];
    for (final (call, fail, run, failure) in calls) {
      for (final (name, error) in failures) {
        test('$call that meets $name fails typed', () async {
          fail(error);

          await expectLater(run(), throwsA(failure));
        });
      }
    }
    for (final (call, fail, run, failure) in calls.take(2)) {
      test('$call that meets a rate limit fails typed at once', () async {
        fail(_rateLimit(2000));

        await expectLater(run(), throwsA(failure));
      });
    }
  });

  test('a status whose write is refused after a logout on the way is '
      'dropped', () async {
    client
      ..presenceWriteGate = Completer<void>()
      ..presenceWriteErrors.add(_matrixError('M_UNKNOWN_TOKEN'));
    final result = datasource.publishStatus(_status(StatusPreset.away, 'F'));
    await pumpEventQueue();

    client.isLoggedIn = false;
    client.presenceWriteGate!.complete();

    expect(await result, const OwnStatusPublishResult.dropped());
  });

  test('a status waiting out a rate limit is dropped after a logout', () {
    fakeAsync((async) {
      final older = publishBehindRateLimit(async);

      client.isLoggedIn = false;
      async.elapse(const Duration(minutes: 1));

      expect(older(), const OwnStatusPublishResult.dropped());
      expect(client.presenceWrites, 1);
    });
  });

  group('two sources of one client', () {
    test('a status written by the newer source is not overwritten', () async {
      client.allPushNotificationsMuted = true;
      client.statusMsg = null;
      client.presenceReadGate = Completer<void>();
      final older = datasource.publishDoNotDisturb();
      await pumpEventQueue();

      final newer = MatrixOwnPresenceSource(
        client,
        _NoJitter(),
        const StatusPresetStore(),
      );
      final status = newer.publishStatus(_status(StatusPreset.away, 'Focus'));
      await pumpEventQueue();
      client.presenceReadGate!.complete();
      await Future.wait([older, status]);

      expect(client.writes.last, 'presence $_me unavailable Focus');
    });
  });

  group('publishStatus', () {
    for (final (preset, presence) in [
      (StatusPreset.available, 'online'),
      (StatusPreset.away, 'unavailable'),
      (StatusPreset.doNotDisturb, 'unavailable'),
      (StatusPreset.onHoliday, 'unavailable'),
      (StatusPreset.offline, 'offline'),
    ]) {
      test('writes ${preset.name} as $presence', () async {
        client.isMuted = preset == StatusPreset.doNotDisturb;

        await datasource.publishStatus(_status(preset, 'Focus'));

        expect(client.writes, ['presence $_me $presence Focus']);
      });
    }

    test('tells the status was sent', () async {
      expect(
        await datasource.publishStatus(_status(StatusPreset.away, 'Focus')),
        const OwnStatusPublishResult.sent(),
      );
    });

    test('a status asked after logout is dropped and writes nothing', () async {
      client.isLoggedIn = false;

      expect(
        await datasource.publishStatus(_status(StatusPreset.away, 'Focus')),
        const OwnStatusPublishResult.dropped(),
      );
      expect(client.presenceWrites, 0);
    });

    for (final (failure, result) in [
      (Exception('no network'), const OwnStatusPublishResult.dropped()),
      (_matrixError('M_FORBIDDEN'), const OwnStatusPublishResult.dropped()),
      (null, const OwnStatusPublishResult.sent()),
    ]) {
      test('a status replaced while its write is on the way is $result when '
          'the write ends with ${failure ?? 'success'}', () async {
        client.presenceWriteGate = Completer<void>();
        if (failure != null) client.presenceWriteErrors.add(failure);
        final older = datasource.publishStatus(
          _status(StatusPreset.available, 'Old'),
        );
        await pumpEventQueue();

        final newer = datasource.publishStatus(
          _status(StatusPreset.away, 'New'),
        );
        client.presenceWriteGate!.complete();

        expect(await older, result);
        expect(await newer, const OwnStatusPublishResult.sent());
        expect(client.writes.last, 'presence $_me unavailable New');
      });
    }

    test('a refused write is not retried', () async {
      client.presenceWriteErrors.add(_matrixError('M_FORBIDDEN'));

      await expectLater(
        datasource.publishStatus(_status(StatusPreset.away, 'Focus')),
        throwsA(isA<OwnStatusPublishException>()),
      );
      expect(client.presenceWrites, 1);
    });

    test('writes an empty status to clear it', () async {
      await datasource.publishStatus(_status(StatusPreset.away, null));

      expect(client.writes, ['presence $_me unavailable ']);
    });

    test('a failed write reaches the caller and frees the queue', () async {
      client.presenceWriteErrors.add(Exception('no network'));

      await expectLater(
        datasource.publishStatus(_status(StatusPreset.available, 'Focus')),
        throwsA(isA<OwnStatusPublishException>()),
      );
      await datasource.publishStatus(_status(StatusPreset.available, 'Focus'));

      expect(client.writes, ['presence $_me online Focus']);
    });

    for (final (name, refusal, waitMs) in [
      ('the 5 s a rate limit asks for', _rateLimit(5000), 5000),
      ('the 2 s a rate limit asks for', _rateLimit(2000), 2000),
      ('the backoff without a server delay', _noDelayLimit, 2000),
      ('at most 30 s of a longer server delay', _rateLimit(60000), 30000),
    ]) {
      test('waits $name, then writes', () {
        fakeAsync((async) {
          client.presenceWriteErrors.add(refusal);
          datasource.publishStatus(_status(StatusPreset.available, 'Focus'));
          async.elapse(Duration(milliseconds: waitMs) - _justBefore);
          expect(client.writes, isEmpty);

          async.elapse(_justBefore * 2);

          expect(client.writes, ['presence $_me online Focus']);
        });
      });
    }

    test('backs off 1.5 s, then 3 s, with a random of 0.5', () {
      fakeAsync((async) {
        client.presenceWriteErrors.addAll([_noDelayLimit, _noDelayLimit]);
        MatrixOwnPresenceSource(
          client,
          _FixedRandom(0.5),
          const StatusPresetStore(),
        ).publishStatus(_status(StatusPreset.away, 'F'));
        final attempts = <int>[];
        for (final ms in [1499, 1501, 4499, 4501]) {
          async.elapse(Duration(milliseconds: ms) - async.elapsed);
          attempts.add(client.presenceWrites);
        }

        expect(attempts, [1, 2, 2, 3]);
      });
    });

    test('gives up after three rate limited writes', () {
      fakeAsync((async) {
        client.presenceWriteErrors.addAll([
          for (var i = 0; i < 3; i++) _rateLimit(2000),
        ]);
        Object? error;
        datasource
            .publishStatus(_status(StatusPreset.available, 'Focus'))
            .then<void>((_) {}, onError: (Object e) => error = e);

        async.elapse(const Duration(minutes: 1));

        expect(error, isA<OwnStatusPublishException>());
        expect(client.presenceWrites, 3);
      });
    });

    for (final preset in [StatusPreset.available, StatusPreset.offline]) {
      test('writes ${preset.name} as unavailable once Do not disturb turns on '
          'during a rate limit', () {
        fakeAsync((async) {
          client.presenceWriteErrors.add(_rateLimit(5000));
          datasource.publishStatus(_status(preset, 'Focus'));
          async.flushMicrotasks();
          client.isMuted = true;

          async.elapse(const Duration(seconds: 6));

          expect(client.writes, ['presence $_me unavailable Focus']);
        });
      });
    }

    test('writes Do not disturb as online once another client turned it '
        'off', () async {
      await datasource.publishStatus(
        _status(StatusPreset.doNotDisturb, 'Focus'),
      );

      expect(client.writes, ['presence $_me online Focus']);
    });

    test('writes unavailable once Do not disturb is written on, before the '
        'rule syncs', () async {
      await datasource.setDoNotDisturb(true);
      client.writes.clear();

      await datasource.publishStatus(_status(StatusPreset.offline, 'Focus'));

      expect(client.writes, ['presence $_me unavailable Focus']);
    });

    test('writes the preset once Do not disturb is written off, before the '
        'rule syncs', () async {
      client.isMuted = true;
      await datasource.setDoNotDisturb(false);
      client.writes.clear();

      await datasource.publishStatus(_status(StatusPreset.available, 'Focus'));

      expect(client.writes, ['presence $_me online Focus']);
    });

    test('a newer status replaces the one waiting for a rate limit', () {
      fakeAsync((async) {
        final older = publishBehindRateLimit(async);

        datasource.publishStatus(_status(StatusPreset.away, 'New'));
        async.flushMicrotasks();

        expect(older(), const OwnStatusPublishResult.dropped());
        expect(client.writes, ['presence $_me unavailable New']);
        async.elapse(const Duration(minutes: 1));
        expect(client.writes, ['presence $_me unavailable New']);
      });
    });

    test('is not overwritten by a publish that read the old status', () async {
      client.allPushNotificationsMuted = true;
      client.statusMsg = null;
      client.presenceReadGate = Completer<void>();
      final publishing = datasource.publishDoNotDisturb();
      await pumpEventQueue();

      final status = datasource.publishStatus(
        _status(StatusPreset.doNotDisturb, 'Focus'),
      );
      await pumpEventQueue();
      client.presenceReadGate!.complete();
      await Future.wait([publishing, status]);

      expect(client.writes.last, 'presence $_me unavailable Focus');
    });
  });

  group('readStatusMessage', () {
    test('gives the status the server holds', () async {
      expect(await datasource.readStatusMessage(), 'In a meeting');
    });

    for (final blank in [null, '   ']) {
      test('has none when the server holds ${blank ?? 'no text'}', () async {
        client.statusMsg = blank;

        expect(await datasource.readStatusMessage(), isNull);
      });
    }

    test('has none on a presence never set', () async {
      client.presenceReadError = _matrixError('M_NOT_FOUND');

      expect(await datasource.readStatusMessage(), isNull);
    });

    test('fails for an account without a user', () async {
      client.userId = null;

      await expectLater(
        datasource.readStatusMessage(),
        throwsA(
          isA<OwnStatusReadException>().having(
            (e) => e.cause,
            'cause',
            isA<NoActiveClientException>(),
          ),
        ),
      );
    });

    test('lets a programming error through', () async {
      client.presenceReadError = TypeError();

      await expectLater(
        datasource.readStatusMessage(),
        throwsA(isA<TypeError>()),
      );
    });

    test('fails when the server cannot be read', () async {
      client.presenceReadError = Exception('no network');

      await expectLater(
        datasource.readStatusMessage(),
        throwsA(isA<OwnStatusReadException>()),
      );
    });
  });

  group('setDoNotDisturb', () {
    test('tells the written rule to its watchers before it syncs', () async {
      final values = <bool>[];
      final rule = datasource.watchDoNotDisturb().listen(values.add);
      addTearDown(rule.cancel);
      await pumpEventQueue();

      for (final isOn in [true, false]) {
        await datasource.setDoNotDisturb(isOn);
        await pumpEventQueue();
      }

      expect(values, [false, true, false]);
    });

    test('writes the master rule', () async {
      await datasource.setDoNotDisturb(true);

      expect(client.writes, ['rule true']);
    });

    test('waits for a status write on the way', () async {
      client.presenceWriteGate = Completer<void>();
      final status = datasource.publishStatus(_status(StatusPreset.away, 'F'));
      final rule = datasource.setDoNotDisturb(true);
      await pumpEventQueue();
      expect(client.writes, isEmpty);

      client.presenceWriteGate!.complete();
      await Future.wait([status, rule]);

      expect(client.writes, ['presence $_me unavailable F', 'rule true']);
    });

    test('reports a refused rule', () async {
      client.ruleError = _matrixError('M_FORBIDDEN');

      await expectLater(
        datasource.setDoNotDisturb(true),
        throwsA(isA<DoNotDisturbRuleException>()),
      );
    });

    test('the written rule counts until a sync asked after it', () async {
      await datasource.setDoNotDisturb(true);

      await _sync(client);
      expect(datasource.isDoNotDisturbOn, isTrue);

      await _sync(client);
      expect(datasource.isDoNotDisturbOn, isFalse);
    });

    test('the written rule counts while the app shows its own changes as a '
        'sync', () async {
      await datasource.setDoNotDisturb(true);

      for (var echo = 0; echo < 3; echo++) {
        await _sync(client, nextBatch: '');
      }

      expect(datasource.isDoNotDisturbOn, isTrue);
    });

    test('the written rule counts over an older rule that syncs before its '
        'answer', () async {
      client.ruleGate = Completer<void>();
      final writing = datasource.setDoNotDisturb(true);
      await pumpEventQueue();
      await _sync(client, isOn: false);
      client.ruleGate!.complete();
      await writing;

      expect(datasource.isDoNotDisturbOn, isTrue);
    });

    test('an earlier rule synced meanwhile does not end the latest', () async {
      await datasource.setDoNotDisturb(true);
      await _sync(client);
      await datasource.setDoNotDisturb(false);

      await _sync(client, isOn: true);

      expect(datasource.isDoNotDisturbOn, isFalse);
    });

    test('a refused rule keeps the one written before', () async {
      await datasource.setDoNotDisturb(true);
      client.ruleError = _matrixError('M_FORBIDDEN');

      await expectLater(
        datasource.setDoNotDisturb(false),
        throwsA(isA<DoNotDisturbRuleException>()),
      );

      expect(datasource.isDoNotDisturbOn, isTrue);
    });

    test('a written rule does not count for the next user', () async {
      await datasource.setDoNotDisturb(true);

      client.userId = '@next:server';

      expect(datasource.isDoNotDisturbOn, isFalse);
    });

    test('a rule answered after the user changed does not count for the next '
        'user', () async {
      client.ruleGate = Completer<void>();
      final writing = datasource.setDoNotDisturb(true);
      await pumpEventQueue();
      client.userId = '@next:server';
      client.ruleGate!.complete();
      await writing;

      expect(datasource.isDoNotDisturbOn, isFalse);
    });
  });

  for (final (:written, :firstSync, :told) in [
    (written: [true, false], firstSync: true, told: [false, true, false]),
    (written: [true, false], firstSync: false, told: [false, true, false]),
    (
      written: [true, false, false],
      firstSync: true,
      told: [false, true, false],
    ),
    (
      written: [true, false, true],
      firstSync: false,
      told: [false, true, false, true],
    ),
    (
      written: [true, false, true],
      firstSync: true,
      told: [false, true, false, true],
    ),
  ]) {
    test('the last of $written counts when the first sync carries '
        '$firstSync', () async {
      final values = <bool>[];
      final rule = datasource.watchDoNotDisturb().listen(values.add);
      addTearDown(rule.cancel);
      await pumpEventQueue();
      for (final isOn in written) {
        await datasource.setDoNotDisturb(isOn);
      }

      for (final isOn in [firstSync, written.last]) {
        await _sync(client, isOn: isOn);
        expect(datasource.isDoNotDisturbOn, written.last);
      }

      expect(values, told);
    });
  }

  test(
    'a status saved while an older rule syncs has its own presence',
    () async {
      await datasource.setDoNotDisturb(true);
      await datasource.setDoNotDisturb(false);
      await _sync(client, isOn: true);
      client.writes.clear();

      await datasource.publishStatus(_status(StatusPreset.available, 'Focus'));

      expect(client.writes, ['presence $_me online Focus']);
    },
  );

  test(
    'a watcher told the replaced rule is told the last one at once',
    () async {
      final values = <bool>[];
      final rule = datasource.watchDoNotDisturb().listen(values.add);
      addTearDown(rule.cancel);
      await pumpEventQueue();
      await datasource.setDoNotDisturb(true);
      client.ruleGate = Completer<void>();
      final writing = datasource.setDoNotDisturb(false);
      await _sync(client, isOn: false);
      client.ruleGate!.complete();
      await writing;
      await pumpEventQueue();
      expect(values, [false, true, false]);

      await _sync(client);
      await _sync(client);
      expect(values, [false, true, false]);
    },
  );

  group('a rule another client changes after the last write', () {
    test('counts even when nobody read the rule in between', () async {
      await datasource.setDoNotDisturb(true);
      await datasource.setDoNotDisturb(false);

      for (final isOn in [true, false, true]) {
        await _sync(client, isOn: isOn);
      }

      expect(datasource.isDoNotDisturbOn, isTrue);
    });

    test('is told to the watchers once the written rule ends', () async {
      final values = <bool>[];
      var statusChanges = 0;
      final rule = datasource.watchDoNotDisturb().listen(values.add);
      final status = datasource.watchOwnStatusChanges().listen(
        (_) => statusChanges++,
      );
      addTearDown(rule.cancel);
      addTearDown(status.cancel);
      await pumpEventQueue();
      await datasource.setDoNotDisturb(true);
      await datasource.setDoNotDisturb(false);
      await _sync(client, isOn: true);
      expect(values, [false, true, false]);
      statusChanges = 0;

      await _sync(client);

      expect(values, [false, true, false, true]);
      expect(statusChanges, 1);
    });
  });

  group('publishDoNotDisturb while a written rule waits for its sync', () {
    Future<void> publishOnRuleChanges() async {
      final rule = datasource.watchDoNotDisturbRule().listen(
        (_) => unawaited(datasource.publishDoNotDisturb()),
      );
      addTearDown(rule.cancel);
      await pumpEventQueue();
      client.writes.clear();
    }

    test(
      'an older rule that syncs does not bring Do not disturb back',
      () async {
        await const StatusPresetStore().save(
          const StatusPresetOwner(_me),
          StatusPreset.offline,
        );
        client
          ..isMuted = true
          ..field = true;
        await publishOnRuleChanges();
        await datasource.setDoNotDisturb(false);

        await _sync(client, isOn: true);

        expect(client.writes, [
          'rule false',
          'delete $_me $_field',
          'presence $_me offline In a meeting',
        ]);
      },
    );

    test('a rule another device changed is published once the written one '
        'ends', () async {
      await publishOnRuleChanges();
      await datasource.setDoNotDisturb(false);

      await _sync(client, isOn: true);
      expect(client.writes, ['rule false']);
      await _sync(client);

      expect(client.writes, [
        'rule false',
        'set $_me $_field {$_field: true}',
        'presence $_me unavailable In a meeting',
      ]);
    });

    test('a publish over an older rule reads the field only once', () async {
      client
        ..isMuted = true
        ..field = true;
      await datasource.setDoNotDisturb(false);

      await datasource.publishDoNotDisturb();

      expect(client.fieldReads, 1);
    });

    test('a refused rule is not published', () async {
      client
        ..isMuted = true
        ..field = true
        ..ruleError = Exception('refused');
      await publishOnRuleChanges();
      await expectLater(
        datasource.setDoNotDisturb(false),
        throwsA(isA<DoNotDisturbRuleException>()),
      );

      await _sync(client, isOn: true);

      expect(client.writes, isEmpty);
    });
  });

  test('two sources of one client share the written rule', () async {
    client.isMuted = true;
    final other = MatrixOwnPresenceSource(
      client,
      _NoJitter(),
      const StatusPresetStore(),
    );

    await datasource.setDoNotDisturb(false);

    expect(other.isDoNotDisturbOn, isFalse);
  });

  group('logout', () {
    test('while the kept preset is read writes no presence', () async {
      client.allPushNotificationsMuted = true;
      client.fieldReadError = _matrixError('M_UNRECOGNIZED');
      var muteReads = 0;
      client.onMuteRead = () {
        if (++muteReads == 2) client.isLoggedIn = false;
      };

      await datasource.publishDoNotDisturb();

      expect(client.presenceWrites, 0);
    });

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
        final datasource = MatrixOwnPresenceSource(
          client,
          _NoJitter(),
          const StatusPresetStore(),
        );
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
          final datasource = MatrixOwnPresenceSource(
            client,
            _NoJitter(),
            const StatusPresetStore(),
          );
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
          final datasource = MatrixOwnPresenceSource(
            client,
            _NoJitter(),
            const StatusPresetStore(),
          );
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
        final datasource = MatrixOwnPresenceSource(
          client,
          _NoJitter(),
          const StatusPresetStore(),
        );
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

    final failingRequests = <String, void Function(MatrixOwnPresenceSource)>{
      'reading the status': (datasource) =>
          datasource.readStatusMessage().ignore(),
      'publishing the status': (datasource) => datasource
          .publishStatus(_status(StatusPreset.away, 'Focus'))
          .ignore(),
      'publishing Do not disturb': (datasource) =>
          datasource.publishDoNotDisturb().ignore(),
    };
    for (final MapEntry(key: request, value: send) in failingRequests.entries) {
      test('an unreadable reply when $request never logs its text', () {
        fakeAsync((async) {
          const unreadable = FormatException('Unexpected end', 'Secret plan');
          client.allPushNotificationsMuted = true;
          client.presenceReadError = unreadable;
          client.presenceWriteErrors.add(unreadable);
          Logs().outputEvents.clear();
          send(
            MatrixOwnPresenceSource(
              client,
              _NoJitter(),
              const StatusPresetStore(),
            ),
          );
          async.elapse(const Duration(minutes: 1));

          final logged = Logs().outputEvents.map((e) => '${e.exception}');
          expect(logged, contains('FormatException: Unexpected end'));
          expect(logged.join(), isNot(contains('Secret plan')));
        });
      });
    }

    final expected = <String, Exception>{
      ...causes,
      'no connection': const SocketException('no route'),
    };
    for (final MapEntry(key: cause, value: error) in expected.entries) {
      test('logs a presence write failing on $cause as a warning', () {
        fakeAsync((async) {
          final datasource = MatrixOwnPresenceSource(
            client,
            _NoJitter(),
            const StatusPresetStore(),
          );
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

Future<void> _firstError(Stream<Object?> stream) {
  final failed = Completer<void>();
  stream.listen(null, onError: failed.completeError);
  return failed.future;
}
