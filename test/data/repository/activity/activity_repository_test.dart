import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/data/repository/activity/activity_repository.provider.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/repository/activity/activity_repository.dart';
import 'package:twake_chat/utils/client_manager.dart';

import 'activity_sync_events.dart';
import '../../../providers/fake_active_account.dart';
import '../../../utils/thread_unread/thread_fakes.dart';
import '../../datasource_impl/thread/thread_account.dart';

/// THR-M-12 (docs/plan/2026-11-06-threads-mobile-spec.md), slice 1: the
/// unread rooms and the followed threads come from the sync data already in
/// memory, and follow every sync without a refresh. « Unread »: one item per
/// unread room, its unread count, its last message (web D57). « Replies »:
/// the threads followed (an explicit choice wins over taking part; a muted
/// or unfollowed thread is not there), the author and text of their last
/// reply, the room, the start of the root, resolved, unread count (D185).
/// The count of the tab and title: the unread mentions, as the badge of the
/// rooms counts them (rooms and threads, a muted thread counting none).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Written for the threads on: pinned, not left to the default of the flag.
  late bool threadsFlagBefore;
  setUp(() {
    threadsFlagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
  });
  tearDown(() => AppConfig.threadsEnabled = threadsFlagBefore);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // The sync filter of the app: left rooms stay in `client.rooms`.
    _account = ThreadAccount(
      RecordingHomeserver(),
      syncFilter: ClientManager.syncFilter,
    );
    // The room open on screen: all its states (the members) held.
    await _account.receiveRoomState(const []);
    _container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [...activeAccountOverrides(_account), fastActivityRate],
    );
    addTearDown(_container.dispose);
    final repository = _container.listen(activityRepositoryProvider, (_, _) {});
    _repository = repository.read();
    _answerRoot(_lunchRoot());
    _answerRoot(_releaseRoot());
  });

  tearDown(() async {
    await _itemsSubscription?.cancel();
    _itemsSubscription = null;
    await _countSubscription?.cancel();
    _countSubscription = null;
    _items.clear();
    _counts.clear();
  });

  group('« Unread »', _unreadRoomTests);
  group('« Replies »', _followedThreadTests);
  group('« Replies »: a room the user left', _leftRoomTests);
  group('« Replies »: a root that cannot be read', _unreadableRootTests);
  group(
    '« Replies »: a root that fails for a passing reason',
    _passingRootFailureTests,
  );
  group('the unread mentions count', _mentionCountTests);
  group('« Mark as read »', _markReadTests);
}

late ThreadAccount _account;
late ProviderContainer _container;
late ActivityRepository _repository;

const _bob = '@bob:example.org';
const _alice = '@alice:example.org';
const _otherRoomId = '!other:example.org';

final List<List<ActivityItem>> _items = [];
final List<int> _counts = [];
StreamSubscription<List<ActivityItem>>? _itemsSubscription;
StreamSubscription<int>? _countSubscription;

/// What the list shows now, once whatever the sync started has settled.
Future<List<ActivityItem>> _shown() async {
  _itemsSubscription ??= _repository.watchActivity().listen(_items.add);
  await settle(_items);
  expect(_items, isNotEmpty, reason: 'the list emits at once');
  return _items.last;
}

Future<int> _countShown() async {
  _countSubscription ??= _repository.watchUnreadMentionCount().listen(
    _counts.add,
  );
  await settle(_counts);
  expect(_counts, isNotEmpty, reason: 'the count emits at once');
  return _counts.last;
}

List<ActivityItem> _unreadRooms(List<ActivityItem> items) =>
    items.where((item) => item.kind == ActivityKind.unreadRoom).toList();

List<ActivityItem> _threads(List<ActivityItem> items) =>
    items.where((item) => item.kind == ActivityKind.reply).toList();

/// The root of a thread as the server gives it, with the aggregate of the
/// thread: [latest] is its last reply.
typedef _Root = ({
  String id,
  String body,
  Map<String, Object?> latest,
  int count,
  bool participated,
});

Map<String, Object?> _root(_Root root) => {
  ...messageEvent((id: root.id, sender: _bob, body: root.body, at: 7.utc)),
  'room_id': teamRoomId,
  'unsigned': {
    'm.relations': {
      'm.thread': {
        'count': root.count,
        'current_user_participated': root.participated,
        'latest_event': {...root.latest, 'room_id': teamRoomId},
      },
    },
  },
};

/// Whether the user took part in a thread, as the server tells.
enum _Part { tookPart, didNot }

Map<String, Object?> _lunchRoot([_Part part = _Part.tookPart]) => _root((
  id: lunchThread.rootEventId,
  body: 'Lunch on Friday? Pick a place',
  latest: threadReplyEvent((
    id: r'$lunch_last',
    sender: _alice,
    body: 'Ship it',
    at: 10.utc,
  ), lunchThread),
  count: 3,
  participated: part == _Part.tookPart,
));

Map<String, Object?> _releaseRoot() => _root((
  id: releaseThread.rootEventId,
  body: 'Release notes draft',
  latest: threadReplyEvent((
    id: r'$release_old',
    sender: _alice,
    body: 'old reply',
    at: (7, 30).utc,
  ), releaseThread),
  count: 1,
  participated: false,
));

/// The server answers the root of [root] (and what the user took part in).
void _answerRoot(Map<String, Object?> root) => _account.server.answer(
  ServerRoute.get('rooms/$teamRoomId/event/${root['event_id']}'),
  root,
);

/// A sync brings the team room (« Team », Bob, Alice and the user as
/// members) with [timeline], its counters and those of its threads.
class _TeamSync {
  const _TeamSync({
    this.timeline = const [],
    this.notificationCount = 0,
    this.highlightCount = 0,
    this.threads = const {},
    this.state = const [],
  });

  final List<Map<String, Object?>> timeline;
  final int notificationCount;
  final int highlightCount;
  final Map<String, ({int notifications, int highlights})> threads;
  final List<Map<String, Object?>> state;

  Future<void> send() => _account.receiveSync({
    'rooms': {
      'join': {
        teamRoomId: {
          'state': {
            'events': [
              teamNameEvent,
              memberEvent((id: threadOwner, name: 'Me Myself')),
              memberEvent((id: _bob, name: 'Bob Martin')),
              memberEvent((id: _alice, name: 'Alice Durand')),
              ...state,
            ],
          },
          'timeline': {'events': timeline, 'limited': false},
          'unread_notifications': {
            'notification_count': notificationCount,
            'highlight_count': highlightCount,
          },
          'unread_thread_notifications': {
            for (final thread in threads.entries)
              thread.key: {
                'notification_count': thread.value.notifications,
                'highlight_count': thread.value.highlights,
              },
          },
        },
      },
    },
  });
}

Future<void> _choose(ThreadRef thread, WirePref pref) =>
    _chooseAll({thread: pref});

/// The choices of the user, as one `app.twake.chat.thread_prefs` content.
Future<void> _chooseAll(Map<ThreadRef, WirePref> choices) =>
    _account.receiveThreadPrefs([
      for (final choice in choices.entries) prefEntry(choice.key, choice.value),
    ]);

void _unreadRoomTests() {
  test('an unread room is one item: its name, its unread count, its last '
      'message and who sent it', () async {
    await _TeamSync(
      timeline: [
        messageEvent((id: r'$m1', sender: _bob, body: 'first', at: 9.utc)),
        messageEvent((
          id: r'$m2',
          sender: _alice,
          body: 'second',
          at: (9, 10).utc,
        )),
        messageEvent((
          id: r'$m3',
          sender: _bob,
          body: 'see you there',
          at: (9, 20).utc,
        )),
      ],
      notificationCount: 3,
    ).send();

    final rooms = _unreadRooms(await _shown());

    expect(rooms, hasLength(1));
    final room = rooms.single;
    expect(room.roomId, teamRoomId);
    expect(room.roomName, 'Team');
    expect(room.unreadCount, 3);
    expect(room.quote, 'see you there');
    expect(room.authorName, 'Bob Martin');
    expect(room.time, sameInstant((9, 20).utc));
  });

  test('a read room is not in « Unread »', () async {
    await _TeamSync(
      timeline: [
        messageEvent((id: r'$m1', sender: _bob, body: 'old', at: 9.utc)),
      ],
    ).send();

    expect(_unreadRooms(await _shown()), isEmpty);
  });

  test('a room whose only unread replies are in a followed thread is unread, '
      'with their count', () async {
    await _choose(lunchThread, WirePref.follow);
    await _TeamSync(
      threads: {lunchThread.rootEventId: (notifications: 2, highlights: 0)},
    ).send();

    final room = _unreadRooms(await _shown()).single;

    expect(room.roomId, teamRoomId);
    expect(room.unreadCount, 2);
  });

  test('a new message in a read room makes it join « Unread » without a '
      'refresh', () async {
    await _TeamSync(
      timeline: [
        messageEvent((id: r'$m1', sender: _bob, body: 'old', at: 9.utc)),
      ],
    ).send();
    expect(_unreadRooms(await _shown()), isEmpty);

    await _TeamSync(
      timeline: [
        messageEvent((
          id: r'$m2',
          sender: _bob,
          body: 'are you there?',
          at: 11.utc,
        )),
      ],
      notificationCount: 1,
    ).send();

    final room = _unreadRooms(await _shown()).single;
    expect(room.quote, 'are you there?');
    expect(room.unreadCount, 1);
  });

  test('a room read on another device leaves « Unread » without a '
      'refresh', () async {
    await _TeamSync(
      timeline: [
        messageEvent((
          id: r'$m1',
          sender: _bob,
          body: 'see you there',
          at: 9.utc,
        )),
      ],
      notificationCount: 1,
    ).send();
    expect(_unreadRooms(await _shown()), hasLength(1));

    await const _TeamSync().send();

    expect(_unreadRooms(await _shown()), isEmpty);
  });
}

void _followedThreadTests() {
  test('a thread the user took part in shows the author and text of its last '
      'reply, its room, the start of its root and its unread count', () async {
    await _TeamSync(
      threads: {lunchThread.rootEventId: (notifications: 2, highlights: 0)},
    ).send();

    final thread = _threads(await _shown()).single;

    expect(thread.roomId, teamRoomId);
    expect(thread.roomName, 'Team');
    expect(thread.threadRootId, lunchThread.rootEventId);
    expect(thread.threadTitle, startsWith('Lunch on Friday'));
    expect(thread.authorName, 'Alice Durand');
    expect(thread.quote, 'Ship it');
    expect(thread.unreadCount, 2);
    expect(thread.time, sameInstant(10.utc));
  });

  test('a thread followed by choice, all read, is in « Replies » with '
      'nothing unread', () async {
    _answerRoot(_lunchRoot(_Part.didNot));
    await const _TeamSync().send();
    await _choose(lunchThread, WirePref.follow);

    final thread = _threads(await _shown()).single;

    expect(thread.threadRootId, lunchThread.rootEventId);
    expect(thread.quote, 'Ship it');
    expect(thread.unreadCount, 0);
  });

  /// Beside each thread left out, the release thread is followed by choice:
  /// the list is not empty for want of a source.
  test('a thread the user wrote in, then unfollowed, is not in '
      '« Replies »', () async {
    await _chooseAll({
      lunchThread: WirePref.unfollow,
      releaseThread: WirePref.follow,
    });
    await _TeamSync(
      threads: {lunchThread.rootEventId: (notifications: 2, highlights: 0)},
    ).send();

    expect(_threads(await _shown()).map((t) => t.threadRootId), [
      releaseThread.rootEventId,
    ]);
  });

  test('a muted thread is not in « Replies »', () async {
    await _chooseAll({
      lunchThread: WirePref.mute,
      releaseThread: WirePref.follow,
    });
    await _TeamSync(
      threads: {lunchThread.rootEventId: (notifications: 2, highlights: 0)},
    ).send();

    expect(_threads(await _shown()).map((t) => t.threadRootId), [
      releaseThread.rootEventId,
    ]);
  });

  test('a thread the user does not follow is not in « Replies »', () async {
    _answerRoot(_lunchRoot(_Part.didNot));
    await _chooseAll({releaseThread: WirePref.follow});
    await _TeamSync(
      threads: {lunchThread.rootEventId: (notifications: 2, highlights: 0)},
    ).send();

    expect(_threads(await _shown()).map((t) => t.threadRootId), [
      releaseThread.rootEventId,
    ]);
  });

  test('muting a followed thread on the web takes it out of « Replies » '
      'without a refresh', () async {
    await const _TeamSync().send();
    await _choose(lunchThread, WirePref.follow);
    expect(_threads(await _shown()), hasLength(1));

    await _choose(lunchThread, WirePref.mute);

    expect(_threads(await _shown()), isEmpty);
  });

  test('a resolved thread is marked resolved, a reopened one is not, without '
      'a refresh', () async {
    await _TeamSync(state: [_resolved(lunchThread, true)]).send();
    await _choose(lunchThread, WirePref.follow);
    expect(_threads(await _shown()).single.isResolved, isTrue);

    await _TeamSync(state: [_resolved(lunchThread, false)]).send();

    expect(_threads(await _shown()).single.isResolved, isFalse);
  });

  test('a reply the user sends from another device makes the thread followed '
      'and shows as its last reply, without a refresh', () async {
    await const _TeamSync().send();
    expect(_threads(await _shown()), isEmpty);

    await _TeamSync(
      timeline: [
        threadReplyEvent((
          id: r'$mine',
          sender: threadOwner,
          body: 'On it',
          at: 11.utc,
        ), releaseThread),
      ],
    ).send();

    final thread = _threads(await _shown()).single;
    expect(thread.threadRootId, releaseThread.rootEventId);
    expect(thread.quote, 'On it');
    expect(thread.authorName, 'Me Myself');
    expect(thread.time, sameInstant(11.utc));
  });

  test('a new reply in a followed thread becomes its last reply without a '
      'refresh', () async {
    await const _TeamSync().send();
    await _choose(lunchThread, WirePref.follow);
    expect(_threads(await _shown()).single.quote, 'Ship it');

    await _TeamSync(
      timeline: [
        threadReplyEvent((
          id: r'$late',
          sender: _bob,
          body: 'Running late',
          at: 12.utc,
        ), lunchThread),
      ],
      threads: {lunchThread.rootEventId: (notifications: 1, highlights: 0)},
    ).send();

    final thread = _threads(await _shown()).single;
    expect(thread.quote, 'Running late');
    expect(thread.authorName, 'Bob Martin');
    expect(thread.unreadCount, 1);
  });
}

Map<String, Object?> _resolved(ThreadRef thread, bool resolved) => {
  'type': 'app.twake.chat.thread_resolved',
  'state_key': thread.rootEventId,
  'sender': threadOwner,
  'event_id': '\$resolved${thread.rootEventId}$resolved',
  'origin_server_ts': (8, resolved ? 1 : 2).utc.millisecondsSinceEpoch,
  'content': {'resolved': resolved},
};

/// Review of PR #3624 (activity_datasource_impl.dart:148): the app syncs
/// with `includeLeave`, so a room the user left stays in the rooms of the
/// client. « Replies » shows the threads of the rooms the user is in only,
/// as « Unread » does.
void _leftRoomTests() {
  test('a thread followed by choice in a room the user left is not in '
      '« Replies »', () async {
    await const _TeamSync().send();
    await _choose(lunchThread, WirePref.follow);
    expect(_threads(await _shown()), hasLength(1), reason: 'joined: shown');

    await _account.receiveSync({
      'rooms': {
        'leave': {teamRoomId: <String, Object?>{}},
      },
    });

    expect(_threads(await _shown()), isEmpty);
  });
}

/// Review of PR #3624 (activity_datasource_impl.dart:186-195): the root of
/// a followed thread that cannot be read (gone, forbidden, server down) is
/// not asked again at every change of the lists: a bounded number of
/// requests, whatever the number of changes.
void _unreadableRootTests() {
  const changes = 6;
  const maxRequests = 3;

  for (final error in ServerError.values) {
    test('a followed thread whose root fails (${error.status}) is asked a '
        'bounded number of times across $changes changes', () async {
      _account.server.fail(lunchRootLookup, error);
      await const _TeamSync().send();
      await _choose(lunchThread, WirePref.follow);
      await _shown();

      for (var change = 1; change <= changes; change++) {
        await _TeamSync(
          timeline: [
            messageEvent((
              id: '\$news$change',
              sender: _bob,
              body: 'news $change',
              at: (9, change).utc,
            )),
          ],
        ).send();
        await _shown();
      }

      expect(
        _account.server.callsTo(lunchRootLookup),
        hasLength(lessThanOrEqualTo(maxRequests)),
      );
    });
  }
}

/// Review of PR #3624 (activity_datasource_impl.dart:155, jbrnzl): a root
/// that fails for a passing reason (the server down, a request that times
/// out) is asked again later, unlike a root gone or forbidden: once the
/// server is back, the followed thread shows in « Replies ».
void _passingRootFailureTests() {
  Future<void> newsSync(int change) async {
    await _TeamSync(
      timeline: [
        messageEvent((
          id: '\$news$change',
          sender: _bob,
          body: 'news $change',
          at: (9, change).utc,
        )),
      ],
    ).send();
    await _shown();
  }

  for (final (what, breakRoot) in [
    (
      'the server answers 500',
      () => _account.server.fail(lunchRootLookup, ServerError.down),
    ),
    (
      'the request times out',
      () => _account.server.loseResponses(lunchRootLookup),
    ),
  ]) {
    test('$what across 4 changes, then the server recovers: after 4 more '
        'changes the followed thread shows in « Replies »', () async {
      breakRoot();
      await const _TeamSync().send();
      await _choose(lunchThread, WirePref.follow);
      await _shown();
      for (var change = 1; change <= 4; change++) {
        await newsSync(change);
      }
      expect(_threads(await _shown()), isEmpty, reason: 'the root fails');

      _account.server.recover(lunchRootLookup);
      for (var change = 5; change <= 8; change++) {
        await newsSync(change);
      }

      expect(_threads(await _shown()), hasLength(1));
    });
  }
}

void _mentionCountTests() {
  test('the count is the unread mentions of the rooms and of their threads, '
      'followed or not', () async {
    _answerRoot(_lunchRoot(_Part.didNot));
    await _TeamSync(
      notificationCount: 1,
      highlightCount: 1,
      threads: {lunchThread.rootEventId: (notifications: 2, highlights: 2)},
    ).send();

    expect(await _countShown(), 3);
  });

  test('the mentions of a muted thread do not count', () async {
    await _choose(lunchThread, WirePref.mute);
    await _TeamSync(
      notificationCount: 1,
      highlightCount: 1,
      threads: {lunchThread.rootEventId: (notifications: 2, highlights: 2)},
    ).send();

    expect(await _countShown(), 1);
  });

  test('with no unread mention, the count is 0', () async {
    await const _TeamSync(notificationCount: 4).send();

    expect(await _countShown(), 0);
  });

  test('the count follows the sync without a refresh', () async {
    await const _TeamSync(notificationCount: 1, highlightCount: 1).send();
    expect(await _countShown(), 1);

    await const _TeamSync().send();

    expect(await _countShown(), 0);
  });
}

/// « Mark as read » reads the main timeline and the threads of the room
/// (THR-M-06, maintainer decision of 11/11: one unthreaded receipt on the
/// newest event, which covers every thread; see
/// test/utils/thread_unread/mark_room_and_all_threads_read_test.dart).
void _markReadTests() {
  late RecordingThreadClient client;
  late ProviderContainer container;

  setUp(() {
    client = RecordingThreadClient();
    when(client.clientName).thenReturn('account-a');
    when(client.userID).thenReturn(threadOwner);
    when(client.receiptsPublicByDefault).thenReturn(true);
    when(
      client.roomPreviewLastEvents,
    ).thenReturn({EventTypes.Message, EventTypes.Encrypted});
    when(client.onSync).thenReturn(CachedStreamController());
    when(client.onTimelineEvent).thenReturn(CachedStreamController());
    when(client.onHistoryEvent).thenReturn(CachedStreamController());
    when(client.onRoomState).thenReturn(CachedStreamController());
    when(client.onAccountData).thenReturn(CachedStreamController());
    final room = Room(id: _otherRoomId, client: client);
    when(client.rooms).thenReturn([room]);
    when(client.getRoomById(_otherRoomId)).thenReturn(room);
    final reply = Event(
      type: EventTypes.Message,
      content: {
        'msgtype': 'm.text',
        'body': 'newest, in a thread',
        'm.relates_to': {
          'rel_type': RelationshipTypes.thread,
          'event_id': r'$root',
          'is_falling_back': true,
        },
      },
      eventId: r'$newest',
      senderId: _bob,
      originServerTs: 10.utc,
      room: room,
    );
    final main = Event(
      type: EventTypes.Message,
      content: const {'msgtype': 'm.text', 'body': 'main'},
      eventId: r'$main',
      senderId: _bob,
      originServerTs: 9.utc,
      room: room,
    );
    when(client.database).thenReturn(StoredEvents([reply, main]));
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [...activeAccountOverrides(client), fastActivityRate],
    );
    addTearDown(container.dispose);
  });

  test(
    'reads the room up to its newest event, thread replies included',
    () async {
      final repository = container
          .listen(activityRepositoryProvider, (_, _) {})
          .read();

      await repository.markRoomRead(_otherRoomId);

      expect(client.receipts.map((r) => r.eventId), [r'$newest']);
      expect(client.receipts.single.threadId, isNull);
      expect(client.fullyRead, [r'$main']);
    },
  );
}
