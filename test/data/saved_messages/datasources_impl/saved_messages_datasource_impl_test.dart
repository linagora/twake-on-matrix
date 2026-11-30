import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/saved_messages/datasources_impl/saved_messages_datasource_impl.dart';
import 'package:twake_chat/data/saved_messages/models/saved_messages_content.dart';
import 'package:twake_chat/data/saved_messages/repositories/saved_messages_repository_impl.dart';
import 'package:twake_chat/data/saved_messages/sources/saved_messages_sessions.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/exceptions/saved_messages_exception.dart';
import 'package:twake_chat/domain/saved_messages/usecases/set_message_saved_usecase.dart';

import '../../../fake_client.dart';

const _type = SavedMessagesContent.accountDataType;
const _room = '!room:example.org';

class _ServerClient extends Client {
  _ServerClient(super.clientName, this._userId)
    : super(httpClient: FakeMatrixApi(), database: MockDatabase());

  final String _userId;

  Map<String, Object?>? server;

  final List<String> calls = [];

  final List<Completer<void>> writeGates = [];

  Exception? writeError;

  Exception? readError;

  void Function()? afterWrite;

  @override
  String? get userID => _userId;

  @override
  Future<Map<String, Object?>> getAccountData(
    String userId,
    String type,
  ) async {
    calls.add('read');
    final error = readError;
    if (error != null) throw error;
    final content = server;
    if (content == null) {
      throw MatrixException.fromJson({
        'errcode': 'M_NOT_FOUND',
        'error': 'Account data not found',
      });
    }
    return _copy(content);
  }

  @override
  Future<void> setAccountData(
    String userId,
    String type,
    Map<String, Object?> body,
  ) async {
    calls.add('write');
    if (writeGates.isNotEmpty) await writeGates.removeAt(0).future;
    final error = writeError;
    if (error != null) {
      writeError = null;
      throw error;
    }
    server = _copy(body);
    afterWrite?.call();
  }

  void syncAccountData(Map<String, Object?> content) {
    final event = BasicEvent(type: _type, content: _copy(content));
    accountData[_type] = event;
    onSync.add(SyncUpdate(nextBatch: 'next', accountData: [event]));
  }

  void syncWithoutSavedMessages() => onSync.add(SyncUpdate(nextBatch: 'next'));

  List<String> get serverEventIds => [
    for (final entry in (server?['messages'] as List? ?? const []))
      (entry as Map)['eventId'] as String,
  ];

  static Map<String, Object?> _copy(Map<String, Object?> content) =>
      jsonDecode(jsonEncode(content)) as Map<String, Object?>;
}

Map<String, Object?> _entry(String eventId, int savedAt) => {
  'roomId': _room,
  'eventId': eventId,
  'savedAt': savedAt,
};

void main() {
  final now = DateTime.fromMillisecondsSinceEpoch(1764000000000);
  late SavedMessagesSessions sessions;

  setUp(() => sessions = SavedMessagesSessions());

  SavedMessagesDatasourceImpl datasourceOf(Client? client) =>
      SavedMessagesDatasourceImpl(client, sessions);

  SetMessageSavedUseCase useCaseOf(Client? client) => SetMessageSavedUseCase(
    SavedMessagesRepositoryImpl(datasourceOf(client)),
    now: () => now,
  );

  List<String> shown(Client client) => [
    for (final ref in datasourceOf(client).readSavedMessages()) ref.eventId,
  ];

  Future<void> save(Client client, String eventId, {bool isSaved = true}) =>
      useCaseOf(
        client,
      ).execute(roomId: _room, eventId: eventId, isSaved: isSaved);

  test('a save keeps the unknown top-level keys of the content', () async {
    final client = _ServerClient('keys', '@me:example.org')
      ..server = {
        'version': 3,
        'messages': [_entry('old', 1)],
      };

    await save(client, 'new');

    expect(client.server, {
      'version': 3,
      'messages': [_entry('new', now.millisecondsSinceEpoch), _entry('old', 1)],
    });
  });

  test('a save when nothing was ever saved writes the first entry', () async {
    final client = _ServerClient('first', '@me:example.org');

    await save(client, 'first');

    expect(client.server, {
      'messages': [_entry('first', now.millisecondsSinceEpoch)],
    });
  });

  test('a save from the web not yet synced here is kept', () async {
    final client = _ServerClient('web', '@me:example.org')
      ..syncAccountData({'messages': <Object?>[]})
      ..server = {
        'messages': [_entry('from_web', 5)],
      };

    await save(client, 'from_mobile');

    expect(client.serverEventIds, ['from_mobile', 'from_web']);
  });

  test('two quick saves run one after the other and both land', () async {
    final client = _ServerClient('serial', '@me:example.org')
      ..server = {'messages': <Object?>[]};
    final firstWrite = Completer<void>();
    client.writeGates.add(firstWrite);

    final first = save(client, 'a');
    final second = save(client, 'b');
    await pumpEventQueue();

    expect(client.calls, ['read', 'write']);

    firstWrite.complete();
    await Future.wait([first, second]);

    expect(client.calls, ['read', 'write', 'read', 'write']);
    expect(client.serverEventIds, ['b', 'a']);
  });

  test('save then unsave in quick succession ends unsaved', () async {
    final client = _ServerClient('toggle', '@me:example.org')
      ..server = {'messages': <Object?>[]};
    final firstWrite = Completer<void>();
    client.writeGates.add(firstWrite);

    final saving = save(client, 'a');
    final unsaving = save(client, 'a', isSaved: false);
    await pumpEventQueue();
    firstWrite.complete();
    await Future.wait([saving, unsaving]);

    expect(client.serverEventIds, isEmpty);
    expect(datasourceOf(client).readSavedMessages(), isEmpty);
  });

  test('a failed write throws a typed exception and does not block the next '
      'save', () async {
    final client = _ServerClient('failure', '@me:example.org')
      ..server = {'messages': <Object?>[]}
      ..writeError = Exception('network');

    await expectLater(
      save(client, 'a'),
      throwsA(isA<SaveMessageFailedException>()),
    );
    await save(client, 'b');

    expect(client.serverEventIds, ['b']);
  });

  test('without an account a save throws a typed exception', () async {
    await expectLater(
      useCaseOf(null).execute(roomId: _room, eventId: 'a', isSaved: true),
      throwsA(isA<SavedMessagesNoAccountException>()),
    );
    expect(datasourceOf(null).readSavedMessages(), isEmpty);
  });

  test('a pending save of one account neither holds nor touches the other '
      'account', () async {
    final alice = _ServerClient('alice', '@alice:example.org')
      ..server = {'messages': <Object?>[]};
    final bob = _ServerClient('bob', '@bob:example.org')
      ..server = {'messages': <Object?>[]};
    final aliceWrite = Completer<void>();
    alice.writeGates.add(aliceWrite);

    final aliceSave = save(alice, 'alice_message');
    await save(bob, 'bob_message');

    expect(bob.serverEventIds, ['bob_message']);
    expect(alice.serverEventIds, isEmpty);
    expect(datasourceOf(alice).readSavedMessages(), isEmpty);

    aliceWrite.complete();
    await aliceSave;

    expect(alice.serverEventIds, ['alice_message']);
    expect(datasourceOf(bob).readSavedMessages().map((ref) => ref.eventId), [
      'bob_message',
    ]);
  });

  test('bad content on the device reads as empty, without throwing', () {
    final client = _ServerClient('bad', '@me:example.org')
      ..syncAccountData({'messages': 'not a list'});

    expect(datasourceOf(client).readSavedMessages(), isEmpty);
  });

  test('the list shows a save before the sync echoes it, then follows the '
      'sync', () async {
    final client = _ServerClient('echo', '@me:example.org')
      ..syncAccountData({'messages': <Object?>[]})
      ..server = {'messages': <Object?>[]};

    await save(client, 'a');

    expect(datasourceOf(client).readSavedMessages(), [
      SavedMessageRef(roomId: _room, eventId: 'a', savedAt: now),
    ]);

    client.server = {
      'messages': [_entry('from_web', 9)],
    };
    client.syncAccountData({
      'messages': [_entry('from_web', 9)],
    });
    await pumpEventQueue();

    expect(datasourceOf(client).readSavedMessages().map((ref) => ref.eventId), [
      'from_web',
    ]);
  });

  test('a sync older than a save does not hide it, and its echo then hands '
      'over to the sync', () async {
    final client = _ServerClient('stale', '@me:example.org')
      ..syncAccountData({'messages': <Object?>[]})
      ..server = {
        'messages': [_entry('from_web', 5)],
      };

    await save(client, 'from_mobile');
    client.syncAccountData({
      'messages': [_entry('from_web', 5)],
    });
    await pumpEventQueue();

    expect(shown(client), ['from_mobile', 'from_web']);

    client.syncAccountData(client.server!);
    await pumpEventQueue();
    client.syncAccountData({
      'messages': [_entry('later', 7)],
    });

    expect(shown(client), ['later']);
  });

  test('a save stays shown while the server cannot be read, and the next '
      'sync settles it', () async {
    final client = _ServerClient('offline', '@me:example.org')
      ..syncAccountData({'messages': <Object?>[]})
      ..server = {'messages': <Object?>[]};

    await save(client, 'a');
    client
      ..readError = Exception('network')
      ..syncAccountData({'messages': <Object?>[]});
    await pumpEventQueue();

    expect(shown(client), ['a']);

    client
      ..readError = null
      ..server = {
        'messages': [_entry('b', 2)],
      }
      ..syncAccountData({'messages': <Object?>[]});
    await pumpEventQueue();

    expect(shown(client), ['b']);
  });

  test('after a failed read, the next sync settles the save even without '
      'saved messages in it', () async {
    final client = _ServerClient('retry', '@me:example.org')
      ..syncAccountData({'messages': <Object?>[]})
      ..server = {'messages': <Object?>[]};

    await save(client, 'a');
    client
      ..readError = Exception('network')
      ..syncAccountData({'messages': <Object?>[]});
    await pumpEventQueue();
    client
      ..readError = null
      ..server = {
        'messages': [_entry('b', 2)],
      }
      ..syncWithoutSavedMessages();
    await pumpEventQueue();

    expect(shown(client), ['b']);

    client.syncWithoutSavedMessages();
    await pumpEventQueue();

    expect(client.calls, ['read', 'write', 'read', 'read']);
  });

  test('a sync without saved messages does not ask the server while a save '
      'waits for its echo', () async {
    final client = _ServerClient('quiet', '@me:example.org')
      ..syncAccountData({'messages': <Object?>[]})
      ..server = {'messages': <Object?>[]};

    await save(client, 'a');
    client.syncWithoutSavedMessages();
    await pumpEventQueue();

    expect(client.calls, ['read', 'write']);
    expect(shown(client), ['a']);
  });

  test(
    'a save from the web synced while the write is in flight is shown',
    () async {
      final client = _ServerClient('in_flight', '@me:example.org')
        ..syncAccountData({'messages': <Object?>[]})
        ..server = {'messages': <Object?>[]};
      final write = Completer<void>();
      client.writeGates.add(write);

      final saving = save(client, 'mine');
      await pumpEventQueue();
      final both = {
        'messages': [
          _entry('web', 2),
          _entry('mine', now.millisecondsSinceEpoch),
        ],
      };
      client.afterWrite = () => client.server = both;
      client.syncAccountData(both);
      write.complete();
      await saving;
      await pumpEventQueue();

      expect(shown(client), ['web', 'mine']);
    },
  );

  test(
    'a save with no sync during its write asks the server nothing more',
    () async {
      final client = _ServerClient('no_sync', '@me:example.org')
        ..syncAccountData({'messages': <Object?>[]})
        ..server = {'messages': <Object?>[]};

      await save(client, 'mine');
      await pumpEventQueue();

      expect(client.calls, ['read', 'write']);
    },
  );

  test('a change while the watcher is paused is not lost', () async {
    final client = _ServerClient('paused', '@me:example.org')
      ..syncAccountData({'messages': <Object?>[]});
    final seen = <List<String>>[];
    late StreamSubscription<List<SavedMessageRef>> subscription;
    subscription = datasourceOf(client).watchSavedMessages().listen((refs) {
      seen.add([for (final ref in refs) ref.eventId]);
      if (seen.length == 1) subscription.pause();
    });
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    client.syncAccountData({
      'messages': [_entry('web', 2)],
    });
    await pumpEventQueue();
    subscription.resume();
    await pumpEventQueue();

    expect(seen, [
      <String>[],
      ['web'],
    ]);
  });

  test('the watched list follows the server once a sync disagrees with a '
      'save', () async {
    final client = _ServerClient('reconcile', '@me:example.org')
      ..syncAccountData({'messages': <Object?>[]})
      ..server = {'messages': <Object?>[]};
    final seen = <List<String>>[];
    final subscription = datasourceOf(client).watchSavedMessages().listen(
      (refs) => seen.add([for (final ref in refs) ref.eventId]),
    );
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    await save(client, 'mine');
    client.server = {
      'messages': [_entry('web', 2)],
    };
    client.syncAccountData(client.server!);
    await pumpEventQueue();

    expect(seen, [
      <String>[],
      ['mine'],
      ['web'],
    ]);
  });

  test('the echo of one account does not release the save of the other '
      'account', () async {
    final alice = _ServerClient('alice_echo', '@alice:example.org')
      ..syncAccountData({'messages': <Object?>[]})
      ..server = {'messages': <Object?>[]};
    final bob = _ServerClient('bob_echo', '@bob:example.org')
      ..syncAccountData({'messages': <Object?>[]})
      ..server = {'messages': <Object?>[]};

    await save(alice, 'alice_message');
    await save(bob, 'bob_message');
    bob.syncAccountData(bob.server!);
    await pumpEventQueue();

    expect(alice.calls, ['read', 'write']);
    expect(datasourceOf(alice).readSavedMessages().map((ref) => ref.eventId), [
      'alice_message',
    ]);
  });

  test('a save keeps the entries this device cannot read', () async {
    final unreadable = {'roomId': _room, 'eventId': 'web', 'savedAt': '6'};
    final client = _ServerClient('unreadable', '@me:example.org')
      ..server = {
        'messages': [_entry('readable', 5), unreadable],
      };

    await save(client, 'from_mobile');

    expect(client.server!['messages'], [
      _entry('from_mobile', now.millisecondsSinceEpoch),
      _entry('readable', 5),
      unreadable,
    ]);
  });

  test('a save over messages that are not a list fails and leaves the '
      'server as it was', () async {
    final client = _ServerClient('not_a_list', '@me:example.org')
      ..server = {
        'messages': {'from': 'a newer client'},
      };

    await expectLater(
      save(client, 'a'),
      throwsA(isA<SaveMessageFailedException>()),
    );
    expect(client.calls, ['read']);
    expect(client.server, {
      'messages': {'from': 'a newer client'},
    });
  });

  test('the watched list follows the sync and the saves made here', () async {
    final client = _ServerClient('watch', '@me:example.org')
      ..syncAccountData({
        'messages': [_entry('a', 1)],
      })
      ..server = {
        'messages': [_entry('a', 1)],
      };
    final seen = <List<String>>[];
    final subscription = datasourceOf(client).watchSavedMessages().listen(
      (refs) => seen.add([for (final ref in refs) ref.eventId]),
    );
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    client.syncAccountData({
      'messages': [_entry('web', 2), _entry('a', 1)],
    });
    await pumpEventQueue();
    client.server = {
      'messages': [_entry('web', 2), _entry('a', 1)],
    };
    await save(client, 'mine');
    await pumpEventQueue();

    expect(seen, [
      ['a'],
      ['web', 'a'],
      ['mine', 'web', 'a'],
    ]);
  });
}
