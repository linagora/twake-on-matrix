import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/presence/datasources_impl/presence_datasource_impl.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';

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
  Error? serverError;
  Object? doNotDisturbField;
  Exception? profileError;
  Completer<void>? profileGate;
  final profileReads = <String>[];
  final writes = <String>[];
  Exception? presenceWriteError;
  Exception? fieldWriteError;

  @override
  final _CountedChanges onPresenceChanged = _CountedChanges();

  @override
  String? get userID => _me;

  @override
  Future<Map<String, Object?>> getProfileField(
    String userId,
    String keyName,
  ) async {
    profileReads.add('$userId $keyName');
    final field = doNotDisturbField;
    await profileGate?.future;
    final profileError = this.profileError;
    if (profileError != null) throw profileError;
    if (field == null) throw _notFound;
    return {keyName: field};
  }

  @override
  Future<Map<String, Object?>> setProfileField(
    String userId,
    String keyName,
    Map<String, Object?> body,
  ) async {
    writes.add('set $userId $keyName $body');
    final profileError = fieldWriteError ?? this.profileError;
    if (profileError != null) throw profileError;
    return {};
  }

  @override
  Future<Map<String, Object?>> deleteProfileField(
    String userId,
    String keyName,
  ) async {
    writes.add('delete $userId $keyName');
    final profileError = fieldWriteError ?? this.profileError;
    if (profileError != null) throw profileError;
    return {};
  }

  @override
  Future<void> setPresence(
    String userId,
    PresenceType presence, {
    String? statusMsg,
  }) async {
    final presenceWriteError = this.presenceWriteError;
    if (presenceWriteError != null) throw presenceWriteError;
    writes.add('presence $userId ${presence.name} $statusMsg');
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

const _alice = '@alice:server';
const _me = '@me:server';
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
      recheckEvery: const Duration(milliseconds: 40),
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

  test('says offline when the server fails and nothing is cached', () async {
    await watch();

    expect(values, [const PersonPresence(status: PresenceStatus.offline)]);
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

  group('publishDoNotDisturb', () {
    setUp(() {
      client.server = GetPresenceResponse(
        presence: PresenceType.online,
        statusMsg: 'In a meeting',
      );
    });

    test(
      'turned on sets the field, then unavailable with the status kept',
      () async {
        await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: true);

        expect(client.writes, [
          'set $_me $_field {$_field: true}',
          'presence $_me unavailable In a meeting',
        ]);
      },
    );

    test(
      'turned off deletes the field, then online with the status kept',
      () async {
        client.doNotDisturbField = true;

        await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: false);

        expect(client.writes, [
          'delete $_me $_field',
          'presence $_me online In a meeting',
        ]);
      },
    );

    test(
      'still sets the presence on a server without profile fields',
      () async {
        client.profileError = _matrixError('M_UNRECOGNIZED');

        await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: true);

        expect(client.writes.last, 'presence $_me unavailable In a meeting');
      },
    );

    test('a failed presence write does not undo the field or throw', () async {
      client.presenceWriteError = Exception('presence disabled');

      await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: true);

      expect(client.writes, ['set $_me $_field {$_field: true}']);
    });

    test('a failed read of the own presence writes no presence', () async {
      client.server = null;

      await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: true);

      expect(client.writes, ['set $_me $_field {$_field: true}']);
    });

    test('a network error on the field does not stop the presence', () async {
      client.profileError = Exception('no network');

      await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: false);

      expect(client.writes.last, 'presence $_me online In a meeting');
    });

    test('writes nothing when the field already says the same', () async {
      client.doNotDisturbField = true;
      await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: true);

      client.doNotDisturbField = null;
      await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: false);

      expect(client.writes, isEmpty);
    });

    test('repairs a field left on by a failed delete', () async {
      client.doNotDisturbField = true;
      client.fieldWriteError = Exception('no network');
      await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: false);

      client.fieldWriteError = null;
      await PresenceDatasourceImpl(client).publishDoNotDisturb(isOn: false);

      expect(client.writes, [
        'delete $_me $_field',
        'presence $_me online In a meeting',
        'delete $_me $_field',
        'presence $_me online In a meeting',
      ]);
    });

    test('does nothing without an active client', () async {
      await PresenceDatasourceImpl(null).publishDoNotDisturb(isOn: true);

      expect(client.writes, isEmpty);
    });
  });

  group('Do not disturb read again', () {
    Future<void> wait() =>
        Future<void>.delayed(const Duration(milliseconds: 120));

    test('shows the moon once the field is set after the first read', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      await watch();

      client.doNotDisturbField = true;
      await wait();

      expect(values.map((presence) => presence?.status), [
        PresenceStatus.away,
        PresenceStatus.doNotDisturb,
      ]);
    });

    test('reads again after a failed read', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      client.profileError = Exception('no network');
      await watch();

      client.profileError = null;
      client.doNotDisturbField = true;
      await wait();

      expect(values.last?.status, PresenceStatus.doNotDisturb);
    });

    test('shows away again once a set field is cleared', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      client.doNotDisturbField = true;
      await watch();

      client.doNotDisturbField = null;
      await wait();

      expect(values.last?.status, PresenceStatus.away);
    });

    test('a refresh does not take the answer of an older read', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      client.doNotDisturbField = true;
      client.profileGate = Completer<void>();
      await watch();

      client.doNotDisturbField = null;
      client.onPresenceChanged.add(_presence(PresenceType.unavailable));
      await pumpEventQueue();
      client.profileGate!.complete();
      await wait();

      expect(values.last?.status, PresenceStatus.away);
    });

    test('stops reading when it is cancelled during a read', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      client.profileGate = Completer<void>();
      final subscription = await watch();
      await subscription.cancel();

      client.profileGate!.complete();
      await wait();
      final reads = client.profileReads.length;
      await wait();

      expect(client.profileReads, hasLength(reads));
    });

    test('gives up after a few reads', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      await watch();

      await Future<void>.delayed(const Duration(milliseconds: 800));

      expect(client.profileReads.length, lessThanOrEqualTo(11));
    });

    test('stops reading when nobody listens any more', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      final subscription = await watch();
      await subscription.cancel();
      final reads = client.profileReads.length;

      await wait();

      expect(client.profileReads, hasLength(reads));
    });

    test('stops reading when the person is no longer away', () async {
      client.server = GetPresenceResponse(presence: PresenceType.unavailable);
      await watch();

      client.onPresenceChanged.add(_presence(PresenceType.online));
      await pumpEventQueue();
      final reads = client.profileReads.length;
      await wait();

      expect(client.profileReads, hasLength(reads));
    });

    test('shares one read between the rows of the same person', () async {
      client.cached = _presence(PresenceType.unavailable);
      client.profileGate = Completer<void>();
      await watch(readFromServer: false);
      await watch(readFromServer: false);
      await watch(readFromServer: false);
      expect(client.profileReads, hasLength(1));

      client.profileGate!.complete();
      await pumpEventQueue();
    });

    test('keeps the answer for a few seconds', () async {
      client.cached = _presence(PresenceType.unavailable);
      client.doNotDisturbField = true;
      final first = await watch(readFromServer: false);
      await first.cancel();
      await watch(readFromServer: false);

      expect(client.profileReads, hasLength(1));
    });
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
