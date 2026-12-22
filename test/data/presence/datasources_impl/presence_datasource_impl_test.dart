import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/presence/datasources_impl/do_not_disturb_reader.dart';
import 'package:twake_chat/data/presence/datasources_impl/presence_datasource_impl.dart';
import 'package:twake_chat/data/presence/datasources_impl/presence_datasource_impl.provider.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

/// Counts who listens to the presence changes.
class _CountedChanges extends CachedStreamController<CachedPresence> {
  int listeners = 0;
  late final _controller = StreamController<CachedPresence>.broadcast(
    onListen: () => listeners++,
    onCancel: () => listeners--,
  );

  @override
  Stream<CachedPresence> get stream => _controller.stream;

  @override
  void add(CachedPresence value) => _controller.add(value);
}

class _FakeClient extends Fake implements Client {
  CachedPresence? cached;
  GetPresenceResponse? server;
  final serverReads = <String>[];
  Completer<void>? serverGate;
  Object? serverError;
  Object? doNotDisturbField;
  Exception? profileError;
  Completer<void>? profileGate;
  final profileReads = <String>[];
  final profileReadStarts = <DateTime>[];
  final profileAnswers = <bool?>[];
  DateTime Function() now = DateTime.now;

  @override
  final _CountedChanges onPresenceChanged = _CountedChanges();

  @override
  Future<Map<String, Object?>> getProfileField(
    String userId,
    String keyName,
  ) async {
    profileReads.add('$userId $keyName');
    final startedAt = now();
    profileReadStarts.add(startedAt);
    final field = doNotDisturbField;
    await profileGate?.future;
    final profileError = this.profileError;
    if (profileError != null) {
      profileAnswers.add(null);
      throw profileError;
    }
    final isTooLate = now().difference(startedAt) >= _doNotDisturbReadTimeout;
    profileAnswers.add(isTooLate ? null : field == true);
    if (field == null) throw _notFound;
    return {keyName: field};
  }

  @override
  Future<CachedPresence> fetchCurrentPresence(
    String userId, {
    bool fetchOnlyFromCached = false,
  }) async {
    expect(fetchOnlyFromCached, isTrue);
    return cached ?? CachedPresence.neverSeen(userId);
  }

  @override
  Future<GetPresenceResponse> getPresence(String userId) async {
    serverReads.add(userId);
    await serverGate?.future;
    final serverError = this.serverError;
    if (serverError != null) throw serverError;
    final server = this.server;
    if (server == null) throw Exception('presence unavailable');
    return server;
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

const _alice = '@alice:server';
const _bob = '@bob:server';
const _firstRecheck = Duration(seconds: 30);
final _start = DateTime(2026, 12, 15);
const _doNotDisturbReadTimeout = Duration(seconds: 35);
const _field = 'app.twake.chat.do_not_disturb';

MatrixException _matrixError(String errcode) =>
    MatrixException.fromJson({'errcode': errcode, 'error': errcode});

final _notFound = _matrixError('M_NOT_FOUND');

CachedPresence _presence(
  PresenceType type, {
  int? lastActiveAgo,
  String? statusMsg,
  bool? currentlyActive,
}) => CachedPresence(type, lastActiveAgo, statusMsg, currentlyActive, _alice);

void main() {
  late _FakeClient client;
  late List<PersonPresence?> values;
  PresenceDatasourceImpl? datasource;

  setUp(() {
    datasource = null;
    client = _FakeClient();
    values = [];
  });

  Future<StreamSubscription<PersonPresence?>> watch({
    bool readFromServer = true,
  }) async {
    final subscription = (datasource ??= PresenceDatasourceImpl(
      client,
    )).watchPresence(_alice, readFromServer: readFromServer).listen(values.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    return subscription;
  }

  test('asks the server on every listen, after the cached value', () async {
    client.cached = _presence(PresenceType.unavailable);
    client.server = GetPresenceResponse(
      presence: PresenceType.online,
      statusMsg: 'In a meeting',
    );

    await watch();

    expect(client.serverReads, [_alice]);
    expect(values, [
      const PersonPresence(status: PresenceStatus.away),
      const PersonPresence(
        status: PresenceStatus.online,
        statusMessage: 'In a meeting',
      ),
    ]);
  });

  test('waits for the server when nothing is cached', () async {
    client.server = GetPresenceResponse(presence: PresenceType.online);

    await watch();

    expect(values, [const PersonPresence(status: PresenceStatus.online)]);
  });

  test('keeps the cached value when the server fails', () async {
    client.cached = _presence(PresenceType.unavailable);

    await watch();

    expect(values, [const PersonPresence(status: PresenceStatus.away)]);
  });

  test('says nothing when the server fails and nothing is cached', () async {
    await watch();

    expect(values, [null]);
  });

  test('an unreadable reply never logs its text', () async {
    client.serverError = const FormatException('Unexpected end', 'Secret plan');
    Logs().outputEvents.clear();

    await watch();

    final logged = Logs().outputEvents.map((e) => '${e.exception}');
    expect(logged, contains('FormatException: Unexpected end'));
    expect(logged.join(), isNot(contains('Secret plan')));
    expect(values, [null]);
  });

  test('shows the cached value without asking the server', () async {
    client.cached = _presence(PresenceType.unavailable);
    client.server = GetPresenceResponse(presence: PresenceType.online);

    await watch(readFromServer: false);

    expect(client.serverReads, isEmpty);
    expect(values, [const PersonPresence(status: PresenceStatus.away)]);
  });

  test(
    'says offline without asking the server when nothing is cached',
    () async {
      client.server = GetPresenceResponse(presence: PresenceType.online);

      await watch(readFromServer: false);

      expect(client.serverReads, isEmpty);
      expect(values, [const PersonPresence(status: PresenceStatus.offline)]);
    },
  );

  test('lets a programming error through', () async {
    client.serverError = StateError('bug');
    final errors = <Object>[];
    final subscription = PresenceDatasourceImpl(client)
        .watchPresence(_alice, readFromServer: true)
        .listen(values.add, onError: errors.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    expect(errors, [isA<StateError>()]);
    expect(values, isEmpty);
  });

  for (final readFromServer in [true, false]) {
    test('then emits each change of that person only '
        '(readFromServer: $readFromServer)', () async {
      client.server = GetPresenceResponse(presence: PresenceType.offline);
      await watch(readFromServer: readFromServer);

      client.onPresenceChanged
        ..add(_presence(PresenceType.unavailable))
        ..add(
          CachedPresence(PresenceType.online, null, null, null, '@bob:server'),
        );
      await pumpEventQueue();

      expect(values.map((presence) => presence?.status), [
        PresenceStatus.offline,
        PresenceStatus.away,
      ]);
    });
  }

  test('keeps a change that lands while the server is read', () async {
    client.serverGate = Completer<void>();
    client.server = GetPresenceResponse(presence: PresenceType.offline);
    await watch();

    client.onPresenceChanged.add(_presence(PresenceType.online));
    client.serverGate!.complete();
    await pumpEventQueue();

    expect(values.map((presence) => presence?.status), [PresenceStatus.online]);
  });

  for (final readFromServer in [true, false]) {
    test('stops listening to the changes when cancelled '
        '(readFromServer: $readFromServer)', () async {
      final subscription = await watch(readFromServer: readFromServer);
      expect(client.onPresenceChanged.listeners, 1);

      await subscription.cancel();

      expect(client.onPresenceChanged.listeners, 0);
    });
  }

  test('emits null without an active client', () async {
    final values = await PresenceDatasourceImpl(
      null,
    ).watchPresence(_alice, readFromServer: true).toList();

    expect(values, [null]);
  });

  group('Do not disturb', () {
    test('is read only for a person who is unavailable', () async {
      client.server = GetPresenceResponse(presence: PresenceType.online);
      client.doNotDisturbField = true;

      await watch();

      expect(client.profileReads, isEmpty);
      expect(values, [const PersonPresence(status: PresenceStatus.online)]);
    });

    test(
      'shows an unavailable person with the field true as Do not disturb',
      () async {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        client.doNotDisturbField = true;

        await watch();

        expect(client.profileReads, ['$_alice $_field']);
        expect(values.map((presence) => presence?.status), [
          PresenceStatus.away,
          PresenceStatus.doNotDisturb,
        ]);
      },
    );

    for (final field in <Object>[false, 'true']) {
      test('keeps away when the field is $field', () async {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        client.doNotDisturbField = field;

        await watch();

        expect(values.map((presence) => presence?.status), [
          PresenceStatus.away,
        ]);
      });
    }

    test('keeps away when the field is absent', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);

      await watch();

      expect(values.map((presence) => presence?.status), [PresenceStatus.away]);
    });

    test('keeps away on a server without profile fields', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      client.profileError = _matrixError('M_UNRECOGNIZED');

      await watch();

      expect(values.map((presence) => presence?.status), [PresenceStatus.away]);
    });

    test('keeps away when the field cannot be read', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      client.profileError = Exception('no network');

      await watch();

      expect(values.map((presence) => presence?.status), [PresenceStatus.away]);
    });

    test('drops the field of a presence that a change replaced', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      client.doNotDisturbField = true;
      client.profileGate = Completer<void>();
      await watch();

      client.onPresenceChanged.add(_presence(PresenceType.online));
      await pumpEventQueue();
      client.profileGate!.complete();
      await pumpEventQueue();

      expect(values.map((presence) => presence?.status), [
        PresenceStatus.away,
        PresenceStatus.online,
      ]);
    });

    test('does not flash away while Do not disturb is read again', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      client.doNotDisturbField = true;
      await watch();

      client.onPresenceChanged.add(
        _presence(PresenceType.unavailable, statusMsg: 'Focus'),
      );
      await pumpEventQueue();

      expect(values.map((presence) => presence?.status), [
        PresenceStatus.away,
        PresenceStatus.doNotDisturb,
        PresenceStatus.doNotDisturb,
      ]);
      expect(values.last?.statusMessage, 'Focus');
    });

    test('shows away once the field is gone', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      client.doNotDisturbField = true;
      await watch();

      client.doNotDisturbField = null;
      client.onPresenceChanged.add(
        _presence(PresenceType.unavailable, statusMsg: 'Back soon'),
      );
      await pumpEventQueue();

      expect(
        values.last,
        const PersonPresence(
          status: PresenceStatus.away,
          statusMessage: 'Back soon',
        ),
      );
    });
  });

  group('Do not disturb read again', () {
    StreamSubscription<PersonPresence?> watchAt(
      FakeAsync async, {
      bool readFromServer = true,
    }) {
      final subscription =
          (datasource ??= PresenceDatasourceImpl(
                client,
                doNotDisturbReader: DoNotDisturbReader(
                  client,
                  now: async.getClock(_start).now,
                  random: _NoJitter(),
                ),
              ))
              .watchPresence(_alice, readFromServer: readFromServer)
              .listen(values.add);
      async.flushMicrotasks();
      return subscription;
    }

    test('shows the moon once the field is set after the first read', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        watchAt(async);

        client.doNotDisturbField = true;
        async.elapse(_firstRecheck);

        expect(values.map((presence) => presence?.status), [
          PresenceStatus.away,
          PresenceStatus.doNotDisturb,
        ]);
      });
    });

    test('reads again after a failed read', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        client.profileError = Exception('no network');
        watchAt(async);

        client.profileError = null;
        client.doNotDisturbField = true;
        async.elapse(_firstRecheck);

        expect(values.last?.status, PresenceStatus.doNotDisturb);
      });
    });

    test('shows away again once a set field is cleared', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        client.doNotDisturbField = true;
        watchAt(async);

        client.doNotDisturbField = null;
        async.elapse(_firstRecheck);

        expect(values.last?.status, PresenceStatus.away);
      });
    });

    test('keeps the moon when a read fails', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        client.doNotDisturbField = true;
        watchAt(async);

        client.profileError = TimeoutException('no answer');
        async.elapse(_firstRecheck);

        expect(client.profileReads, hasLength(2));
        expect(values.map((presence) => presence?.status), [
          PresenceStatus.away,
          PresenceStatus.doNotDisturb,
        ]);
      });
    });

    test('waits longer between each read', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        watchAt(async);

        async.elapse(_firstRecheck);
        expect(client.profileReads, hasLength(2));
        async.elapse(_firstRecheck * 2 - const Duration(seconds: 1));
        expect(client.profileReads, hasLength(2));
        async.elapse(const Duration(seconds: 1));
        expect(client.profileReads, hasLength(3));
      });
    });

    test('keeps the moon and waits out a rate limit', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        client.doNotDisturbField = true;
        watchAt(async);

        client.profileError = MatrixException.fromJson({
          'errcode': 'M_LIMIT_EXCEEDED',
          'error': 'Too many requests',
          'retry_after_ms': 120000,
        });
        async.elapse(_firstRecheck);
        expect(client.profileReads, hasLength(2));
        async.elapse(const Duration(seconds: 119));
        expect(client.profileReads, hasLength(2));
        async.elapse(const Duration(seconds: 1));

        expect(client.profileReads, hasLength(3));
        expect(values.last?.status, PresenceStatus.doNotDisturb);
      });
    });

    test('a refresh does not take the answer of an older read', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        client.doNotDisturbField = true;
        client.profileGate = Completer<void>();
        watchAt(async);

        client.doNotDisturbField = null;
        client.onPresenceChanged.add(_presence(PresenceType.unavailable));
        async.flushMicrotasks();
        client.profileGate!.complete();
        async.flushMicrotasks();

        expect(values.last?.status, PresenceStatus.away);
      });
    });

    test('stops reading when it is cancelled during a read', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        client.profileGate = Completer<void>();
        final subscription = watchAt(async);
        unawaited(subscription.cancel());
        async.flushMicrotasks();

        client.profileGate!.complete();
        async.elapse(const Duration(hours: 2));

        expect(client.profileReads, hasLength(1));
      });
    });

    test('gives up after ten rechecks', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        watchAt(async);

        async.elapse(const Duration(hours: 2));

        expect(client.profileReads, hasLength(11));
      });
    });

    test(
      'spends no recheck on a rate limit that starts after it is planned',
      () {
        fakeAsync((async) {
          final reader = DoNotDisturbReader(
            client,
            now: async.getClock(_start).now,
            random: _NoJitter(),
          );
          datasource = PresenceDatasourceImpl(
            client,
            doNotDisturbReader: reader,
          );
          client.server = GetPresenceResponse(
            presence: PresenceType.unavailable,
          );
          watchAt(async);
          async.elapse(const Duration(seconds: 10));

          client.profileError = MatrixException.fromJson({
            'errcode': 'M_LIMIT_EXCEEDED',
            'error': 'Too many requests',
            'retry_after_ms': 60000,
          });
          unawaited(reader.isOn(_bob, isWanted: () => true));
          async.flushMicrotasks();
          client.profileError = null;
          async.elapse(const Duration(hours: 2));

          expect(
            client.profileReads.where((read) => read.startsWith(_alice)),
            hasLength(11),
          );
        });
      },
    );

    test('stops reading when nobody listens any more', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        final subscription = watchAt(async);
        unawaited(subscription.cancel());
        async.flushMicrotasks();

        async.elapse(const Duration(hours: 2));

        expect(client.profileReads, hasLength(1));
      });
    });

    test('stops reading when the person is no longer away', () {
      fakeAsync((async) {
        client.server = GetPresenceResponse(presence: PresenceType.unavailable);
        watchAt(async);

        client.onPresenceChanged.add(_presence(PresenceType.online));
        async.elapse(const Duration(hours: 2));

        expect(client.profileReads, hasLength(1));
      });
    });

    test('shares one read between the rows of the same person', () {
      fakeAsync((async) {
        client.cached = _presence(PresenceType.unavailable);
        client.profileGate = Completer<void>();
        watchAt(async, readFromServer: false);
        watchAt(async, readFromServer: false);
        watchAt(async, readFromServer: false);
        expect(client.profileReads, hasLength(1));

        client.profileGate!.complete();
        async.flushMicrotasks();
      });
    });

    test('keeps the answer for ten seconds', () {
      fakeAsync((async) {
        client.cached = _presence(PresenceType.unavailable);
        client.doNotDisturbField = true;
        unawaited(watchAt(async, readFromServer: false).cancel());
        async.elapse(const Duration(seconds: 9));
        unawaited(watchAt(async, readFromServer: false).cancel());
        async.flushMicrotasks();
        expect(client.profileReads, hasLength(1));

        async.elapse(const Duration(seconds: 1));
        watchAt(async, readFromServer: false);
        expect(client.profileReads, hasLength(2));
      });
    });
  });

  group('Do not disturb emitter invariants', () {
    for (var seed = 0; seed < 50; seed++) {
      test('hold through the events of sequence $seed', () {
        fakeAsync((async) {
          final random = Random(seed);
          client.cached = _presence(PresenceType.unavailable);
          client.now = async.getClock(_start).now;
          final subscription = PresenceDatasourceImpl(
            client,
            doNotDisturbReader: DoNotDisturbReader(
              client,
              now: async.getClock(_start).now,
              random: _NoJitter(),
            ),
          ).watchPresence(_alice, readFromServer: false).listen(values.add);
          var latest = PresenceType.unavailable;
          var readsSinceChange = 0;
          var isCancelled = false;

          int readsAwaited() => [
            for (
              var i = client.profileAnswers.length;
              i < client.profileReads.length;
              i++
            )
              if (client.now().difference(client.profileReadStarts[i]) <
                  _doNotDisturbReadTimeout)
                i,
          ].length;

          void step(void Function() event) {
            final readsBefore = client.profileReads.length;
            final valuesBefore = values.length;
            event();
            async.flushMicrotasks();
            final reads = client.profileReads.length - readsBefore;
            final awaited = readsAwaited();
            if (isCancelled) {
              expect(reads, 0);
              expect(values, hasLength(valuesBefore));
              expect(async.pendingTimers, hasLength(awaited));
              return;
            }
            final isReading = awaited > 0;
            final knownOn =
                client.profileAnswers.lastWhere(
                  (answer) => answer != null,
                  orElse: () => false,
                ) ??
                false;
            readsSinceChange += reads;
            expect(readsSinceChange, lessThanOrEqualTo(11));
            expect(async.pendingTimers.length, lessThanOrEqualTo(1 + awaited));
            if (latest == PresenceType.unavailable) {
              expect(
                values.last?.status,
                isReading
                    ? anyOf(PresenceStatus.away, PresenceStatus.doNotDisturb)
                    : knownOn
                    ? PresenceStatus.doNotDisturb
                    : PresenceStatus.away,
              );
            } else {
              expect(
                values.last?.status,
                latest == PresenceType.online
                    ? PresenceStatus.online
                    : PresenceStatus.offline,
              );
              expect(async.pendingTimers, hasLength(awaited));
            }
          }

          final events = <void Function()>[
            () {
              latest = PresenceType.values[random.nextInt(3)];
              readsSinceChange = 0;
              client.onPresenceChanged.add(_presence(latest));
            },
            () => client.doNotDisturbField = true,
            () => client.doNotDisturbField = null,
            () => client.profileError = Exception('no network'),
            () => client.profileError = MatrixException.fromJson({
              'errcode': 'M_LIMIT_EXCEEDED',
              'error': 'Too many requests',
              'retry_after_ms': 60000,
            }),
            () => client.profileError = null,
            () => client.profileGate ??= Completer<void>(),
            () {
              client.profileGate?.complete();
              client.profileGate = null;
            },
            () => async.elapse(Duration(seconds: 1 + random.nextInt(400))),
            () => async.elapse(Duration(seconds: 1 + random.nextInt(400))),
            () {
              if (random.nextInt(4) > 0) return;
              isCancelled = true;
              unawaited(subscription.cancel());
            },
          ];
          step(() {});
          for (var i = 0; i < 80; i++) {
            step(events[random.nextInt(events.length)]);
          }
          step(() {
            client.profileGate?.complete();
            client.profileGate = null;
            async.elapse(const Duration(hours: 2));
          });
          unawaited(subscription.cancel());
          async.flushMicrotasks();
        });
      });
    }
  });

  test('keeps one datasource while nobody watches a presence', () async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [activeMatrixClientProvider.overrideWith((ref) => client)],
    );
    final first = container.read(presenceDatasourceProvider);

    await container.pump();

    expect(container.read(presenceDatasourceProvider), same(first));
  });

  group('toPersonPresence', () {
    test('is online when the server says currently active', () {
      final presence = PresenceDatasourceImpl.toPersonPresence(
        _presence(PresenceType.unavailable, currentlyActive: true),
      );

      expect(presence.status, PresenceStatus.online);
    });

    test('is away when unavailable', () {
      final presence = PresenceDatasourceImpl.toPersonPresence(
        _presence(PresenceType.unavailable),
      );

      expect(presence.status, PresenceStatus.away);
    });

    test('keeps the last activity', () {
      final presence = PresenceDatasourceImpl.toPersonPresence(
        _presence(PresenceType.offline, lastActiveAgo: 60000),
      );

      expect(DateTime.now().difference(presence.lastActiveAt!).inMinutes, 1);
    });

    test('drops a blank status', () {
      final presence = PresenceDatasourceImpl.toPersonPresence(
        _presence(PresenceType.online, statusMsg: '  '),
      );

      expect(presence.statusMessage, isNull);
    });
  });
}
