import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/domain/keychain_sharing/keychain_sharing_manager.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';
import 'package:twake_chat/utils/platform_infos.dart';

import '../../fake_client.dart';

const _userId = '@admin:fakeServer';
const _httpKey = 'http_$_userId';

/// MockDatabase answers null to `delete`, which `Client.clear` awaits.
/// [whileClearing] runs while the SDK clears, before it drops the token: a
/// sync callback still running at logout.
class _ClearableDatabase extends MockDatabase {
  _ClearableDatabase({this.whileClearing});

  final Future<void> Function()? whileClearing;

  @override
  Future<void> delete() async {}

  @override
  Future<void> storeSyncFilterId(String syncFilterId) async {}

  @override
  Future<void> clear() async => whileClearing?.call();
}

/// The SDK rethrows only when both `clear` and its fallback `delete` fail.
class _FailingDatabase extends _ClearableDatabase {
  _FailingDatabase({super.whileClearing});

  @override
  Future<void> delete() async => throw Exception('disk full');

  @override
  Future<void> clear() async {
    await super.clear();
    throw Exception('disk full');
  }
}

/// A logged-in account: its own events are the ones of [userID].
class _OwnClient extends TwakeClient {
  _OwnClient() : super('testclient', database: MockDatabase());

  @override
  String? get userID => '@me:example.org';
}

void main() {
  // This level is gated by the flag (off by default until #3609).
  late bool threadsFlagBefore;
  setUp(() {
    threadsFlagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
  });
  tearDown(() => AppConfig.threadsEnabled = threadsFlagBefore);

  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const roomId = '!room:example.org';
  const thread = ThreadRef(roomId, r'$root');

  /// A client whose server answers /sync with [body].
  TwakeClient serverAnswering(Map<String, Object?> body) {
    final client = TwakeClient(
      'testclient',
      database: MockDatabase(),
      httpClient: http_testing.MockClient(
        (_) async => http.Response(jsonEncode(body), 200),
      ),
    );
    client.baseUri = Uri.parse('https://example.org');
    client.bearerToken = 'token';
    return client;
  }

  /// One sync, handled: the SDK emits onSync once it applied the update.
  Future<void> syncOnce(TwakeClient client) async {
    client.onSync.add(await client.sync());
    await pumpEventQueue(times: 50);
  }

  const threeUnreadRepliesSync = {
    'next_batch': 's1',
    'rooms': {
      'join': {
        roomId: {
          'unread_thread_notifications': {
            r'$root': {'notification_count': 3, 'highlight_count': 1},
          },
        },
      },
    },
  };

  test('with threads on, the thread counters of a sync reach the '
      'thread store', () async {
    final client = serverAnswering(threeUnreadRepliesSync);

    await syncOnce(client);

    expect(client.threadUnread.unreadCount(thread), 3);
  });

  test('enables limited timeline history backfill before initialization', () {
    final client = TwakeClient('testclient', database: MockDatabase());

    expect(client.requestHistoryOnLimitedTimeline, isTrue);
  });

  /// Review of #3621 (jbrnzl): with the flag off, off means off.
  group('with threads off', () {
    setUp(() => AppConfig.threadsEnabled = false);

    /// Review of #3621 (nqhhdev): the onSync listener applied the sync to
    /// the store whatever the flag.
    test(
      'the thread counters of a sync never reach the thread store',
      () async {
        final client = serverAnswering(threeUnreadRepliesSync);
        var storeChanges = 0;
        client.threadUnread.addListener(() => storeChanges++);

        await syncOnce(client);

        expect(client.threadUnread.unreadCount(thread), 0);
        expect(storeChanges, 0);
      },
    );

    test('a room left in a sync does not rewrite the saved thread '
        'state', () async {
      const saved =
          '{"counts":{"$roomId":{"\$root":[3,1]}},'
          '"followed":["$roomId|\$root"],"replies":{}}';
      SharedPreferences.setMockInitialValues({
        'thread_unread_testclient': saved,
      });
      final client = serverAnswering({
        'next_batch': 's2',
        'rooms': {
          'leave': {roomId: <String, Object?>{}},
        },
      });
      await client.threadUnread.restore();

      await syncOnce(client);
      await Future<void>.delayed(const Duration(seconds: 2));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('thread_unread_testclient'), saved);
    });

    test('a synced thread reply is not remembered', () async {
      final client = TwakeClient('testclient', database: MockDatabase());
      final room = Room(id: '!room:example.org', client: client);

      client.onTimelineEvent.add(
        Event(
          type: EventTypes.Message,
          content: {
            'msgtype': 'm.text',
            'body': 'in the thread',
            'm.relates_to': {
              'rel_type': RelationshipTypes.thread,
              'event_id': r'$root',
              'is_falling_back': true,
            },
          },
          eventId: r'$reply',
          senderId: '@bob:example.org',
          originServerTs: DateTime.utc(2026, 11, 8),
          room: room,
        ),
      );
      await pumpEventQueue();

      expect(
        client.threadUnread.knownThreadReplyIds(room),
        isNot(contains(r'$reply')),
      );
    });

    test('a synced thread reply writes nothing to the preferences', () async {
      final client = TwakeClient('testclient', database: MockDatabase());
      final room = Room(id: '!room:example.org', client: client);

      client.onHistoryEvent.add(
        Event(
          type: EventTypes.Message,
          content: {
            'msgtype': 'm.text',
            'body': 'older, in the thread',
            'm.relates_to': {
              'rel_type': RelationshipTypes.thread,
              'event_id': r'$root',
              'is_falling_back': true,
            },
          },
          eventId: r'$old_reply',
          senderId: '@bob:example.org',
          originServerTs: DateTime.utc(2026, 11, 1),
          room: room,
        ),
      );
      await pumpEventQueue(times: 50);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().where((k) => k.startsWith('thread_unread_')),
        isEmpty,
      );
    });
  });

  /// THR-M-01: once deleted, a reply loses its thread relation; its id must
  /// be known before that, from the live timeline of any sender.
  test('a thread reply of the live timeline is remembered as one', () async {
    final client = TwakeClient('testclient', database: MockDatabase());
    final room = Room(id: '!room:example.org', client: client);

    client.onTimelineEvent.add(
      Event(
        type: EventTypes.Message,
        content: {
          'msgtype': 'm.text',
          'body': 'in the thread',
          'm.relates_to': {
            'rel_type': RelationshipTypes.thread,
            'event_id': r'$root',
            'is_falling_back': true,
          },
        },
        eventId: r'$reply',
        senderId: '@bob:example.org',
        originServerTs: DateTime.utc(2026, 11, 8),
        room: room,
      ),
    );
    await pumpEventQueue();

    expect(client.threadUnread.knownThreadReplyIds(room), contains(r'$reply'));
  });

  /// THR-M-01 and THR-M-07: the local echo of an own reply carries the transaction id
  /// as event id, and the SDK emits it on onTimelineEvent like a synced
  /// event. Only the synced echo, with its real id, is a thread reply.
  group('own thread reply sent from this device', () {
    const roomId = '!room:example.org';
    const rootId = r'$root';
    const txid = 'txn-1';

    Event ownReply(
      Room room, {
      required String eventId,
      required EventStatus status,
    }) => Event(
      type: EventTypes.Message,
      content: {
        'msgtype': 'm.text',
        'body': 'my reply',
        'm.relates_to': {
          'rel_type': RelationshipTypes.thread,
          'event_id': rootId,
          'is_falling_back': true,
        },
      },
      eventId: eventId,
      senderId: '@me:example.org',
      originServerTs: DateTime.now(),
      status: status,
      unsigned: {
        messageSendingStatusKey: status.intValue,
        'transaction_id': txid,
      },
      room: room,
    );

    test('its local echo, still sending, is neither remembered nor makes '
        'the thread followed', () async {
      final client = _OwnClient();
      final room = Room(id: roomId, client: client);

      client.onTimelineEvent.add(
        ownReply(room, eventId: txid, status: EventStatus.sending),
      );
      await pumpEventQueue();

      expect(
        client.threadUnread.knownThreadReplyIds(room),
        isNot(contains(txid)),
      );
      expect(
        client.threadUnread.isFollowed(const ThreadRef(roomId, rootId)),
        isFalse,
      );
    });

    test('its local echo, failed to send, is neither remembered nor makes '
        'the thread followed', () async {
      final client = _OwnClient();
      final room = Room(id: roomId, client: client);

      client.onTimelineEvent.add(
        ownReply(room, eventId: txid, status: EventStatus.error),
      );
      await pumpEventQueue();

      expect(
        client.threadUnread.knownThreadReplyIds(room),
        isNot(contains(txid)),
      );
      expect(
        client.threadUnread.isFollowed(const ThreadRef(roomId, rootId)),
        isFalse,
      );
    });

    test('its synced echo is remembered by its real id and makes the thread '
        'followed', () async {
      final client = _OwnClient();
      final room = Room(id: roomId, client: client);

      client.onTimelineEvent.add(
        ownReply(room, eventId: txid, status: EventStatus.sending),
      );
      client.onTimelineEvent.add(
        ownReply(room, eventId: r'$my_reply', status: EventStatus.synced),
      );
      await pumpEventQueue();

      expect(client.threadUnread.knownThreadReplyIds(room), {r'$my_reply'});
      expect(
        client.threadUnread.isFollowed(const ThreadRef(roomId, rootId)),
        isTrue,
      );
    });
  });

  /// THR-M-01: a gap in the sync is filled by requestHistory;
  /// those replies come on onHistoryEvent and lose their relation once
  /// deleted, as live ones do.
  test('a thread reply loaded with the history is remembered as one', () async {
    final client = TwakeClient('testclient', database: MockDatabase());
    final room = Room(id: '!room:example.org', client: client);

    client.onHistoryEvent.add(
      Event(
        type: EventTypes.Message,
        content: {
          'msgtype': 'm.text',
          'body': 'older, in the thread',
          'm.relates_to': {
            'rel_type': RelationshipTypes.thread,
            'event_id': r'$root',
            'is_falling_back': true,
          },
        },
        eventId: r'$old_reply',
        senderId: '@bob:example.org',
        originServerTs: DateTime.utc(2026, 11, 1),
        room: room,
      ),
    );
    await pumpEventQueue();

    expect(
      client.threadUnread.knownThreadReplyIds(room),
      contains(r'$old_reply'),
    );
  });

  test('keeps call events out of the room preview', () {
    final client = TwakeClient('testclient', database: MockDatabase());

    expect(
      client.roomPreviewLastEvents,
      containsAll([EventTypes.Message, EventTypes.Encrypted]),
    );
    expect(
      client.roomPreviewLastEvents,
      isNot(contains(EventTypes.CallInvite)),
    );
    expect(
      client.roomPreviewLastEvents,
      isNot(contains(EventTypes.GroupCallMember)),
    );
  });

  test('the line of a call is a room preview', () {
    final client = TwakeClient('testclient', database: MockDatabase());

    expect(client.roomPreviewLastEvents, contains(CallEventTypes.callLine));
  });

  test('a poll start is a room preview', () {
    final client = TwakeClient('testclient', database: MockDatabase());

    expect(client.roomPreviewLastEvents, containsAll(PollEventTypes.starts));
  });

  test('knows the transaction ids it generated since the app started', () {
    final TwakeClient client = _OwnClient();

    final String txid = client.generateUniqueTransactionId();

    expect(client.isOfThisRun(txid), isTrue);
    expect(client.isOfThisRun('from-a-previous-run'), isFalse);
  });

  test('stops keeping the transaction ids of this run once told to', () {
    final TwakeClient client = _OwnClient();
    final String before = client.generateUniqueTransactionId();

    client.forgetTransactionIdsOfThisRun();
    final String after = client.generateUniqueTransactionId();

    expect(client.isOfThisRun(before), isFalse);
    expect(client.isOfThisRun(after), isFalse);
  });

  test('a sync that could not reach the server stays the last outcome while '
      'the SDK retries', () async {
    final client = TwakeClient('testclient', database: MockDatabase());
    Future<void> report(SyncStatusUpdate update) async {
      client.onSyncStatus.add(update);
      await pumpEventQueue();
    }

    await report(
      SyncStatusUpdate(
        SyncStatus.error,
        error: SdkError(
          exception: SyncConnectionException(
            const SocketException('Network is unreachable'),
          ),
        ),
      ),
    );
    await report(const SyncStatusUpdate(SyncStatus.waitingForResponse));
    await report(const SyncStatusUpdate(SyncStatus.processing));
    expect(client.lastSyncFailedOffline, isTrue);

    await report(const SyncStatusUpdate(SyncStatus.finished));
    expect(client.lastSyncFailedOffline, isFalse);
  });

  test('a sync refused by the server is not an offline outcome', () async {
    final client = TwakeClient('testclient', database: MockDatabase());

    client.onSyncStatus.add(
      SyncStatusUpdate(
        SyncStatus.error,
        error: SdkError(
          exception: MatrixException.fromJson({
            'errcode': 'M_UNKNOWN',
            'error': 'boom',
          }),
        ),
      ),
    );
    await pumpEventQueue();

    expect(client.lastSyncFailedOffline, isFalse);
  });

  group('logout and the HTTP session in the keychain', () {
    late Map<String, String> store;
    late TwakeClient client;

    setUp(() {
      store = {
        _httpKey: '{"accessToken":"abcd"}',
        'http_@other:fakeServer': '{}',
      };
      FlutterSecureStorage.setMockInitialValues(store);
      PlatformInfos.isTestingForIOS = true;
    });

    tearDown(() => PlatformInfos.isTestingForIOS = false);

    Future<void> logIn(DatabaseApi database) async {
      client = TwakeClient(
        'testclient',
        database: database,
        httpClient: FakeMatrixApi(),
      );
      await client.checkHomeserver(
        Uri.parse('https://fakeServer.notExisting'),
        checkWellKnown: false,
      );
      await client.init(
        newToken: 'abcd',
        newUserID: _userId,
        newHomeserver: client.homeserver,
        newDeviceName: 'Text Matrix Client',
        newDeviceID: 'GHTYAJCE',
      );
    }

    Future<void> lateSyncCallback() =>
        KeychainSharingManager.saveHttpSession(client);

    test('clear removes the http_ keychain entry of the user', () async {
      await logIn(_ClearableDatabase());

      await client.clear();

      expect(store.containsKey(_httpKey), isFalse);
      expect(store.containsKey('http_@other:fakeServer'), isTrue);
    });

    test(
      'an entry written back while the SDK clears does not survive logout',
      () async {
        await logIn(_ClearableDatabase(whileClearing: lateSyncCallback));

        await client.clear();

        expect(store.containsKey(_httpKey), isFalse);
      },
    );

    test('a send still retrying at logout never reaches the next session, '
        'a new send does', () async {
      // Arrange
      const String sendRoomId = '!1234:example.com';
      await logIn(_ClearableDatabase());
      final Room room = Room(id: sendRoomId, client: client);
      client.rooms.add(room);
      room.sendingQueueEventsByTxId.add('newresend');
      await client.clear();
      await client.init(
        newToken: 'abcd',
        newUserID: _userId,
        newHomeserver: Uri.parse('https://fakeServer.notExisting'),
        newDeviceName: 'Text Matrix Client',
        newDeviceID: 'GHTYAJCE',
      );

      // Act
      final Future<String> pending = client.sendMessage(
        sendRoomId,
        EventTypes.Message,
        'newresend',
        {'body': 'pending'},
      );
      final String sent = await client.sendMessage(
        sendRoomId,
        EventTypes.Message,
        '1234',
        {'body': 'new'},
      );

      // Assert
      expect(sent, isNotEmpty);
      await expectLater(
        pending.timeout(const Duration(milliseconds: 100)),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('a send admitted while the session clears never goes out', () async {
      // Arrange
      late Future<String> admittedWhileClearing;
      await logIn(
        _ClearableDatabase(
          whileClearing: () async {
            admittedWhileClearing = client.sendMessage(
              '!1234:example.com',
              EventTypes.Message,
              'upload',
              {'body': 'uploaded at logout'},
            );
          },
        ),
      );

      // Act
      await client.clear();
      final Future<String> admittedAfterClear = client.sendMessage(
        '!1234:example.com',
        EventTypes.Message,
        'late',
        {'body': 'late'},
      );

      // Assert
      await expectLater(
        Future.any([
          admittedWhileClearing,
          admittedAfterClear,
        ]).timeout(const Duration(milliseconds: 100)),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('the entry is removed even when the SDK cleanup fails', () async {
      await logIn(_FailingDatabase(whileClearing: lateSyncCallback));

      await expectLater(client.clear(), throwsException);

      expect(store.containsKey(_httpKey), isFalse);
    });
  });

  group('reason of a session clear', () {
    late Completer<void> revoked;
    late Completer<void> logoutAnswer;
    late Completer<void> syncAnswer;
    late List<SessionClearReason> clears;
    late List<LoginState> states;
    late TwakeClient client;

    Future<http.Response> answer(http.Request request) async {
      final path = request.url.path;
      if (path.endsWith('/filter')) {
        return http.Response('{"filter_id":"1"}', 200);
      }
      if (path.endsWith('/logout')) {
        revoked.complete();
        await logoutAnswer.future;
        return http.Response('{}', 200);
      }
      if (path.endsWith('/sync')) {
        await revoked.future;
        await syncAnswer.future;
        return http.Response(
          '{"errcode":"M_UNKNOWN_TOKEN","error":"Invalid access token passed."}',
          401,
        );
      }
      return http.Response('{}', 200);
    }

    void openServer() {
      revoked = Completer<void>();
      logoutAnswer = Completer<void>();
      syncAnswer = Completer<void>();
    }

    Future<void> logIn() async {
      await client.init(
        newToken: 'abcd',
        newUserID: _userId,
        newHomeserver: Uri.parse('https://fakeServer.notExisting'),
        newDeviceName: 'Text Matrix Client',
        newDeviceID: 'GHTYAJCE',
        waitForFirstSync: false,
      );
      await pumpEventQueue(times: 50);
      states.clear();
    }

    setUp(() async {
      openServer();
      clears = [];
      states = [];
      client = TwakeClient(
        'testclient',
        database: _ClearableDatabase(),
        httpClient: http_testing.MockClient(answer),
      )..syncErrorTimeoutSec = 0;
      client.onSessionCleared.stream.listen(clears.add);
      client.onLoginStateChanged.stream.listen(states.add);
      await logIn();
    });

    test('a sync refused after the sign-out answer keeps the sign-out as the '
        'only clear', () async {
      final signOut = client.logout();
      logoutAnswer.complete();
      await pumpEventQueue(times: 3);
      syncAnswer.complete();
      await signOut;
      await pumpEventQueue(times: 200);

      expect(clears, [SessionClearReason.logout]);
      expect(states, [LoginState.loggedOut]);
    });

    test('a sync refused before the sign-out answer keeps the sign-out as the '
        'only clear', () async {
      final signOut = client.logout();
      syncAnswer.complete();
      await pumpEventQueue(times: 200);
      logoutAnswer.complete();
      await signOut;
      await pumpEventQueue(times: 50);

      expect(clears, [SessionClearReason.logout]);
      expect(states, [LoginState.loggedOut]);
    });

    test('a token the server revoked is reported as such', () async {
      revoked.complete();
      syncAnswer.complete();
      await pumpEventQueue(times: 200);

      expect(clears, [SessionClearReason.unknownToken]);
      expect(states, [LoginState.loggedOut]);
    });

    test('a token revoked after a sign-out and a new login is reported as '
        'such', () async {
      logoutAnswer.complete();
      syncAnswer.complete();
      await client.logout();
      await pumpEventQueue(times: 200);
      clears.clear();
      openServer();
      await logIn();

      revoked.complete();
      syncAnswer.complete();
      await pumpEventQueue(times: 200);

      expect(clears, [SessionClearReason.unknownToken]);
      expect(states, [LoginState.loggedOut]);
    });
  });
}
