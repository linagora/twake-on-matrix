import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/threaded_read_receipt_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

import '../../fake_client.dart';

const _type = 'app.twake.chat.private_receipts';
const _roomId = '!room:example.org';
const _me = '@me:example.org';

class _ReceiptDatabase extends MockDatabase {
  List<Event> events = const [];

  @override
  Future<List<Event>> getEventList(
    Room room, {
    int start = 0,
    bool onlySending = false,
    int? limit,
  }) async => events;

  @override
  Future<List<String>> getEventIdList(
    Room room, {
    int start = 0,
    bool includeSending = false,
    int? limit,
  }) async => [for (final event in events) event.eventId];

  @override
  Future<void> delete() async {}

  @override
  Future<void> clear() async {}

  @override
  Future<void> storeEventUpdate(
    String roomId,
    StrippedStateEvent event,
    EventUpdateType type,
    Client client,
  ) => Future<void>.delayed(const Duration(milliseconds: 5));

  @override
  Future<void> storeRoomUpdate(
    String roomId,
    SyncRoomUpdate roomUpdate,
    Event? lastEvent,
    Client client,
  ) async {}
}

class _Account {
  _Account() {
    client = TwakeClient(
      'testclient',
      database: database,
      httpClient: http_testing.MockClient((request) async {
        if (request.url.path.endsWith('/sync')) {
          return http.Response(await answerSync(), 200);
        }
        requests.add(request);
        return http.Response('{}', 200);
      }),
    );
    connect();
  }

  final database = _ReceiptDatabase();
  final requests = <http.Request>[];
  late final TwakeClient client;
  Future<String> Function() answerSync = () async => '{"next_batch":"s2"}';

  Future<void> handle(Future<SyncUpdate> asked) async {
    await client.handleSync(await asked);
    await pumpEventQueue();
  }

  void connect() {
    client.baseUri = Uri.parse('https://example.org');
    client.bearerToken = 'token';
  }

  Room get room => Room(id: _roomId, client: client);

  Event event(String eventId) => Event(
    eventId: eventId,
    type: EventTypes.Message,
    content: const {'msgtype': 'm.text', 'body': 'hello'},
    senderId: '@other:example.org',
    originServerTs: DateTime.utc(2026),
    room: room,
  );

  Future<void> sync({Object? receipts, String nextBatch = 's1'}) async {
    await client.handleSync(
      SyncUpdate(
        nextBatch: nextBatch,
        accountData: [
          if (receipts != null)
            BasicEvent(
              type: _type,
              content: Map<String, Object?>.from(receipts as Map),
            ),
        ],
      ),
    );
    await pumpEventQueue();
  }

  Iterable<String> get paths => requests.map((request) => request.url.path);

  Map<String, Object?> get lastBody =>
      jsonDecode(requests.last.body) as Map<String, Object?>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late bool threadsFlagBefore;
  late _Account account;

  setUp(() {
    threadsFlagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    account = _Account();
  });
  tearDown(() => AppConfig.threadsEnabled = threadsFlagBefore);

  Future<void> postRead(_Account account) =>
      account.client.postReceipt(_roomId, ReceiptType.mRead, r'$event');

  String receiptPath(String type) =>
      '/_matrix/client/v3/rooms/!room%3Aexample.org/receipt/$type/%24event';

  group('setting off', () {
    test('without account data the receipt is public', () async {
      await account.sync();

      await postRead(account);

      expect(account.paths.last, receiptPath('m.read'));
    });

    test('with enabled false the receipt is public', () async {
      await account.sync(receipts: {'enabled': false});

      await postRead(account);

      expect(account.paths.last, receiptPath('m.read'));
    });

    test('an emptied account data counts as off', () async {
      await account.sync(receipts: <String, Object?>{});

      await postRead(account);

      expect(account.paths.last, receiptPath('m.read'));
    });
  });

  group('setting on', () {
    setUp(() => account.sync(receipts: {'enabled': true}));

    test('a receipt on the main timeline is private', () async {
      await account.room.setMainTimelineReadMarker(account.event(r'$event'));

      expect(account.paths, contains(receiptPath('m.read.private')));
      expect(account.paths, isNot(contains(receiptPath('m.read'))));
    });

    test('a receipt on a thread is private', () async {
      await account.room.setThreadReadMarker(
        account.event(r'$event'),
        const ThreadRef(_roomId, r'$root'),
      );

      expect(account.paths.single, receiptPath('m.read.private'));
      expect(account.lastBody['thread_id'], r'$root');
    });

    test('mark as read from the list sends no public receipt', () async {
      account.database.events = [account.event(r'$event')];

      await account.room.markRoomAndAllThreadsRead();

      expect(account.lastBody, isNot(contains('m.read')));
      expect(account.lastBody['m.read.private'], r'$event');
    });

    test('the SDK read marker sends no public receipt', () async {
      await account.room.setReadMarker(r'$event', mRead: r'$event');

      expect(account.lastBody, {
        'm.fully_read': r'$event',
        'm.read.private': r'$event',
      });
    });

    test('a public only read marker is turned private', () async {
      await account.client.setReadMarker(_roomId, mRead: r'$event');

      expect(account.lastBody, {'m.read.private': r'$event'});
    });

    test('a posted m.fully_read stays one', () async {
      await account.client.postReceipt(
        _roomId,
        ReceiptType.mFullyRead,
        r'$event',
      );

      expect(account.paths.single, receiptPath('m.fully_read'));
    });

    test('the SDK receipt of a room is private', () async {
      // ignore: deprecated_member_use
      await account.room.postReceipt(r'$event');

      expect(account.paths.single, receiptPath('m.read.private'));
    });

    test('turned off on another device, the next receipt is public', () async {
      await account.sync(receipts: {'enabled': false}, nextBatch: 's2');

      await postRead(account);

      expect(account.paths.last, receiptPath('m.read'));
    });

    test('another account keeps its own choice', () async {
      final other = _Account();
      await other.sync();

      await postRead(other);
      await postRead(account);

      expect(other.paths.single, receiptPath('m.read'));
      expect(account.paths.single, receiptPath('m.read.private'));
    });
  });

  for (final content in <Map<String, Object?>>[
    {'enabled': 'false'},
    {'enabled': null},
    {'disabled': true},
  ]) {
    test('an unreadable value $content sends privately', () async {
      await account.sync(receipts: content);

      await postRead(account);

      expect(account.paths.single, receiptPath('m.read.private'));
    });
  }

  group('before the first sync', () {
    test('the receipts that follow share one wait', () {
      fakeAsync((async) {
        final offline = _Account();

        postRead(offline);
        async.elapse(const Duration(seconds: 5));
        postRead(offline);
        async.elapse(const Duration(seconds: 6));
        expect(offline.paths, hasLength(2));
        postRead(offline);
        async.flushMicrotasks();

        expect(offline.paths, hasLength(3));
      });
    });

    test('a sync that stops starts a new wait', () {
      fakeAsync((async) {
        final offline = _Account();
        postRead(offline);
        async.elapse(const Duration(seconds: 11));
        offline.requests.clear();

        offline.client.backgroundSync = false;
        postRead(offline);
        async.elapse(const Duration(seconds: 9));

        expect(offline.requests, isEmpty);
        async.elapse(const Duration(seconds: 2));
      });
    });

    test('a logout drops the waiting receipts at once', () async {
      final receipt = postRead(account);
      final marker = account.client.setReadMarker(_roomId, mRead: r'$event');
      await pumpEventQueue();

      await account.client.clear();
      await Future.wait([receipt, marker]);

      expect(account.requests, isEmpty);
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('after a logout the sync of the next session counts', () async {
      await account.client.clear();
      account.connect();
      await account.sync();
      account.requests.clear();

      await postRead(account);

      expect(account.paths.single, receiptPath('m.read'));
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('a receipt waits, then follows the synced choice', () async {
      final pending = postRead(account);
      await pumpEventQueue();
      expect(account.requests, isEmpty);

      await account.sync(receipts: {'enabled': false});
      await pending;

      expect(account.paths.single, receiptPath('m.read'));
    });

    test('a stored off value is not trusted until the sync', () async {
      account.client.accountData[_type] = BasicEvent(
        type: _type,
        content: {'enabled': false},
      );

      final pending = postRead(account);
      await pumpEventQueue();
      expect(account.requests, isEmpty);

      await account.sync(receipts: {'enabled': true});
      await pending;

      expect(account.paths.single, receiptPath('m.read.private'));
    });

    test('a local echo is not a sync', () async {
      final pending = postRead(account);

      await account.sync(nextBatch: '');

      expect(account.requests, isEmpty);
      await account.sync();
      await pending;
    });

    test('a stored on value sends privately without waiting', () async {
      account.client.accountData[_type] = BasicEvent(
        type: _type,
        content: {'enabled': true},
      );

      await postRead(account);

      expect(account.paths.single, receiptPath('m.read.private'));
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('m.fully_read alone does not wait', () async {
      await account.client.setReadMarker(_roomId, mFullyRead: r'$event');

      expect(account.lastBody, {'m.fully_read': r'$event'});
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('without any sync the receipt ends up private', () {
      fakeAsync((async) {
        final offline = _Account();

        postRead(offline);
        async.elapse(const Duration(seconds: 9));
        expect(offline.requests, isEmpty);
        async.elapse(const Duration(seconds: 2));

        expect(offline.paths.single, receiptPath('m.read.private'));
      });
    });

    test('after a logout the next session waits for its own sync', () async {
      await account.sync();
      await account.client.clear();
      account.connect();
      account.requests.clear();

      final pending = postRead(account);
      await pumpEventQueue();
      expect(account.requests, isEmpty);

      await account.sync(receipts: {'enabled': true});
      await pending;

      expect(account.paths.single, receiptPath('m.read.private'));
    });
  });

  group('the sync that turns it on', () {
    setUp(() async {
      await account.sync(receipts: {'enabled': false});
      account.answerSync = () async => jsonEncode({
        'next_batch': 's2',
        'account_data': {
          'events': [
            {
              'type': _type,
              'content': {'enabled': true},
            },
          ],
        },
        'rooms': {
          'join': {
            _roomId: {
              'timeline': {
                'events': [
                  for (var i = 0; i < 3; i++)
                    {
                      'type': EventTypes.Message,
                      'content': {'msgtype': 'm.text', 'body': 'hello'},
                      'sender': '@other:example.org',
                      'event_id': '\$new$i',
                      'origin_server_ts': 0,
                    },
                ],
              },
            },
          },
        },
      });
    });

    test('keeps the receipts of its own messages private', () async {
      Future<void>? posted;
      final seen = account.client.onTimelineEvent.stream.listen(
        (_) => posted ??= postRead(account),
      );

      await account.handle(account.client.sync(since: 's1'));
      await posted;
      await seen.cancel();

      expect(account.paths.single, receiptPath('m.read.private'));
    });

    test('is not taken from an off value or other account data', () async {
      account.answerSync = () async => jsonEncode({
        'next_batch': 's2',
        'account_data': {
          'events': [
            {
              'type': 'm.direct',
              'content': {'a': 1},
            },
            {
              'type': _type,
              'content': {'enabled': false},
            },
          ],
        },
      });

      await account.client.sync(since: 's1');
      await postRead(account);

      expect(account.paths.single, receiptPath('m.read'));
    });

    test('lets a later sync turn it off', () async {
      await account.handle(account.client.sync(since: 's1'));
      await account.sync(receipts: {'enabled': false}, nextBatch: 's3');

      await postRead(account);

      expect(account.paths.single, receiptPath('m.read'));
    });
  });

  group('after the sync stops', () {
    setUp(() => account.sync(receipts: {'enabled': false}));

    test('the old off value waits for the next sync', () async {
      account.client.backgroundSync = false;

      final pending = postRead(account);
      await pumpEventQueue();
      expect(account.requests, isEmpty);

      await account.sync(receipts: {'enabled': true}, nextBatch: 's2');
      await pending;

      expect(account.paths.single, receiptPath('m.read.private'));
    });

    test('a single sync releases only the receipts already waiting', () async {
      account.client.backgroundSync = false;
      final waiting = postRead(account);
      await account.sync(nextBatch: 's2');
      await waiting;
      expect(account.paths.single, receiptPath('m.read'));
      account.requests.clear();

      final later = postRead(account);
      await pumpEventQueue();
      expect(account.requests, isEmpty);

      await account.sync(nextBatch: 's3');
      await later;
    });

    test('setting a running sync on keeps the synced value', () async {
      account.answerSync = () => Completer<String>().future;

      account.client.backgroundSync = true;
      await postRead(account);

      expect(account.paths.single, receiptPath('m.read'));
      account.client.backgroundSync = false;
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('after a resume one sync serves the later receipts too', () async {
      account.answerSync = () => Completer<String>().future;
      account.client.backgroundSync = false;
      account.client.backgroundSync = true;
      await account.sync(nextBatch: 's2');

      await postRead(account);

      expect(account.paths.single, receiptPath('m.read'));
      account.client.backgroundSync = false;
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('a sync asked before logout does not count', () async {
      final answer = Completer<String>();
      account.answerSync = () => answer.future;
      final asked = account.client.sync(since: 's1');
      await account.client.clear();
      account.connect();
      final pending = postRead(account);

      answer.complete('{"next_batch":"s2"}');
      await account.handle(asked);
      expect(account.paths, isEmpty);

      account.answerSync = () async => '{"next_batch":"s3"}';
      await account.handle(account.client.sync(since: 's2'));
      await pending;

      expect(account.paths.single, receiptPath('m.read'));
    });

    test('a sync asked before the stop does not count', () async {
      final answer = Completer<String>();
      account.answerSync = () => answer.future;
      final asked = account.client.sync(since: 's1');
      account.client.backgroundSync = false;
      final pending = postRead(account);

      answer.complete('{"next_batch":"s2"}');
      await account.handle(asked);
      expect(account.requests, isEmpty);

      account.answerSync = () async => '{"next_batch":"s3"}';
      await account.handle(account.client.sync(since: 's2'));
      await pending;

      expect(account.paths.single, receiptPath('m.read'));
    });
  });

  test('a room read with a private receipt is not unread', () async {
    account.client.setUserId(_me);
    final room = Room(id: _roomId, client: account.client);
    final last = account.event(r'$event');
    account.database.events = [last];
    room.lastEvent = last;
    expect(room.hasNewMessagesWithThreads, isTrue);

    await room.receiptState.update(
      ReceiptEventContent.fromJson({
        r'$event': {
          'm.read.private': {
            _me: {
              'ts': last.originServerTs.millisecondsSinceEpoch + 1,
              'thread_id': 'main',
            },
          },
        },
      }),
      room,
    );

    expect(room.hasNewMessagesWithThreads, isFalse);
  });
}
