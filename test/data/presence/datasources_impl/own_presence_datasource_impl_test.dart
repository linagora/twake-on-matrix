import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources_impl/own_presence_datasource_impl.dart';

class _FakeClient extends Fake implements Client {
  Object? field;
  Exception? fieldReadError;
  Exception? fieldWriteError;
  Exception? presenceReadError;
  final presenceWriteErrors = <Exception>[];
  String? statusMsg = 'In a meeting';
  Completer<void>? fieldReadGate;
  Completer<void>? presenceReadGate;
  bool isLoggedIn = true;
  final writes = <String>[];
  int fieldReads = 0;
  int presenceWrites = 0;

  @override
  Future<void>? accountDataLoading = Future.value();

  @override
  bool allPushNotificationsMuted = false;

  @override
  String? get userID => _me;

  @override
  bool isLogged() => isLoggedIn;

  @override
  Future<Map<String, Object?>> getProfileField(
    String userId,
    String keyName,
  ) async {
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
    writes.add('set $userId $keyName $body');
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
    writes.add('delete $userId $keyName');
    final error = fieldWriteError;
    if (error != null) throw error;
    field = null;
    return {};
  }

  @override
  Future<GetPresenceResponse> getPresence(String userId) async {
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
  late OwnPresenceDatasourceImpl datasource;

  setUp(() {
    client = _FakeClient();
    datasource = OwnPresenceDatasourceImpl(
      client,
      firstRetry: Duration.zero,
      random: _NoJitter(),
    );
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

    test('retries the presence once the field is written', () async {
      client.allPushNotificationsMuted = true;
      client.presenceWriteErrors.add(Exception('no network'));

      await datasource.publishDoNotDisturb();

      expect(client.writes, [
        'set $_me $_field {$_field: true}',
        'presence $_me unavailable In a meeting',
      ]);
    });

    test('backs off between presence retries and gives up after three', () {
      fakeAsync((async) {
        final datasource = OwnPresenceDatasourceImpl(
          client,
          random: _NoJitter(),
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

    test('writes the presence it owes at the next publish', () async {
      client.allPushNotificationsMuted = true;
      client.presenceWriteErrors.addAll([
        Exception('no network'),
        Exception('no network'),
        Exception('no network'),
      ]);
      await datasource.publishDoNotDisturb();

      await datasource.publishDoNotDisturb();

      expect(client.writes, [
        'set $_me $_field {$_field: true}',
        'presence $_me unavailable In a meeting',
      ]);
    });

    test('waits the delay of a rate limited presence write', () {
      fakeAsync((async) {
        final datasource = OwnPresenceDatasourceImpl(
          client,
          random: _NoJitter(),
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
}
