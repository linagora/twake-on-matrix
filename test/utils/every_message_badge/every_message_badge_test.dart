import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'package:twake_chat/widgets/unread_rooms_badge.dart';

import '../../data/datasource_impl/thread/thread_account.dart';
import 'stored_account.dart';

late StoredAccount _account;

/// "Badge every new message" (`badge_every_message` of
/// `app.twake.chat.room_notification_prefs`): a room at Mentions only or
/// Nothing counts its unread messages as the web does, from the events it
/// holds, since the server only counts what a push rule notifies.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late bool threadsFlagBefore;
  setUp(() async {
    threadsFlagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    SharedPreferences.setMockInitialValues({});
    _account = await StoredAccount.open();
    await _account.receiveInTeam([message(r'$read')]);
    await _account.receiveRead(r'$read');
  });
  tearDown(() => AppConfig.threadsEnabled = threadsFlagBefore);

  group('by notification level', _levelTests);
  group('a change made on the web', _liveTests);
  group('what counts as unread', _unreadTests);
  group('the threads of the room', _threadTests);
}

Future<void> _optionOnAt(RoomLevel level) async {
  await _account.receiveLevel(level);
  await _account.receiveBadgeEveryMessage(true);
}

final _threeMessages = [message(r'$1'), message(r'$2'), message(r'$3')];

void _levelTests() {
  for (final level in [RoomLevel.mentionsOnly, RoomLevel.nothing]) {
    test('at ${level.name}, every unread message counts', () async {
      await _optionOnAt(level);

      await _account.receiveInTeam(_threeMessages);

      expect(_account.badge, 3);
      expect(_account.team.isUnreadWithThreads, isTrue);
    });

    test('at ${level.name} without the option, none counts', () async {
      await _account.receiveLevel(level);

      await _account.receiveInTeam(_threeMessages);

      expect(_account.badge, 0);
    });
  }

  test('the total of the Chats tab counts them', () async {
    await _optionOnAt(RoomLevel.nothing);

    await _account.receiveInTeam(_threeMessages);

    expect(UnreadRoomsBadge.countNotifications(_account, (_) => true), 3);
  });

  test('at Mentions only, a mention is not counted twice', () async {
    await _optionOnAt(RoomLevel.mentionsOnly);

    await _account.receiveInTeam(_threeMessages, notified: 1, highlighted: 1);

    expect(_account.badge, 3);
    expect(_account.team.highlightCountWithThreads, 1);
  });

  test('at Nothing, no mention is marked', () async {
    await _optionOnAt(RoomLevel.nothing);

    await _account.receiveInTeam(_threeMessages, notified: 1, highlighted: 1);

    expect(_account.team.highlightCountWithThreads, 0);
  });

  test('at All messages, the count stays the one of the server', () async {
    await _optionOnAt(RoomLevel.all);

    await _account.receiveInTeam(_threeMessages, notified: 2);

    expect(_account.badge, 2);
  });

  test('at All messages with the pushes off, every message counts', () async {
    await _account.receiveLevel(RoomLevel.all, pushesOff: true);
    await _account.receiveBadgeEveryMessage(true);

    await _account.receiveInTeam(_threeMessages);

    expect(_account.badge, 3);
  });
}

void _liveTests() {
  setUp(() async {
    await _account.receiveLevel(RoomLevel.nothing);
    await _account.receiveInTeam(_threeMessages);
  });

  test('the option turned on counts at once, and tells the lists', () async {
    var told = 0;
    _account.threadUnread.addListener(() => told++);

    await _account.receiveBadgeEveryMessage(true);

    expect(_account.badge, 3);
    expect(told, isPositive);
  });

  test('the option turned off counts no more', () async {
    await _account.receiveBadgeEveryMessage(true);

    await _account.receiveBadgeEveryMessage(false);

    expect(_account.badge, 0);
  });

  test('the level changed to All messages leaves the count to the '
      'server', () async {
    await _account.receiveBadgeEveryMessage(true);

    await _account.receiveLevel(RoomLevel.all);

    expect(_account.badge, 0);
  });

  test('the app opened again counts what it stored', () async {
    await _account.receiveBadgeEveryMessage(true);

    final reopened = await _account.reopen();

    expect(reopened.badge, 3);
  });

  test('the count waits for the message of the same sync to be '
      'stored', () async {
    final reopened = await _account.reopen();

    await reopened.receiveBadgeEveryMessageWith(message(r'$4'));

    expect(reopened.badge, 4);
  });

  test('another account with the same room keeps its own count', () async {
    final other = await StoredAccount.open();
    await other.receiveLevel(RoomLevel.nothing);
    await other.receiveInTeam(_threeMessages);

    await _account.receiveBadgeEveryMessage(true);

    expect(other.badge, 0);
  });

  test('the count goes with the session', () async {
    await _account.receiveBadgeEveryMessage(true);

    await _account.threadUnread.clear();

    expect(_account.badge, 0);
  });
}

void _unreadTests() {
  setUp(() => _optionOnAt(RoomLevel.mentionsOnly));

  test(
    'read on another device up to a message, the later ones count',
    () async {
      await _account.receiveInTeam(_threeMessages);

      await _account.receiveRead(r'$2');
      expect(_account.badge, 1);

      await _account.receiveRead(r'$3');
      expect(_account.badge, 0);
    },
  );

  test('a message of the user reads what comes before it', () async {
    await _account.receiveInTeam([
      message(r'$1'),
      message(r'$mine', sender: threadOwner),
      message(r'$2'),
    ]);

    expect(_account.badge, 1);
  });

  test('only messages count: no edit, reaction, state nor deleted '
      'message', () async {
    await _account.receiveInTeam([
      ..._threeMessages,
      message(
        r'$edit',
        relatesTo: {'rel_type': 'm.replace', 'event_id': r'$1'},
      ),
      message(r'$reaction', type: EventTypes.Reaction),
      {...message(r'$topic', type: EventTypes.RoomTopic), 'state_key': ''},
      redactionOf(r'$2'),
    ]);

    expect(_account.badge, 2);
  });

  test('an encrypted message the app cannot read counts', () async {
    await _account.receiveInTeam([
      message(r'$secret', type: EventTypes.Encrypted),
    ]);

    expect(_account.badge, 1);
  });

  test('the messages of an ignored user do not count', () async {
    await _account.receiveInTeam(_threeMessages);

    await _account.receiveAccountData('m.ignored_user_list', {
      'ignored_users': {bob: <String, Object?>{}},
    });

    expect(_account.badge, 0);
  });

  test('more messages than one page of the database', () async {
    await _account.receiveInTeam([
      for (var i = 0; i < 120; i++) message('\$many$i'),
    ]);

    expect(_account.badge, 120);
  });

  test('after a gap, only the messages the app holds count', () async {
    await _account.receiveInTeam(_threeMessages);

    await _account.receiveInTeam([message(r'$late')], afterGap: true);

    expect(_account.badge, 1);
  });
}

void _threadTests() {
  setUp(() => _optionOnAt(RoomLevel.nothing));

  Future<void> receiveReplies() => _account.receiveInTeam([
    message(r'$1'),
    reply(r'$reply1'),
    reply(r'$reply2'),
  ]);

  test('the replies of a followed thread count', () async {
    _account.threadUnread.markFollowed(lunchThread);

    await receiveReplies();

    expect(_account.badge, 3);
  });

  test('the replies of another thread do not count', () async {
    _account.server.answer(lunchRootLookup, message(r'$lunch'));

    await receiveReplies();

    expect(_account.badge, 1);
  });

  test('the server tells the user wrote in the thread: it counts', () async {
    _account.server.answer(lunchRootLookup, {
      ...message(r'$lunch', sender: threadOwner),
    });

    await receiveReplies();
    await _account.counted();

    expect(_account.badge, 3);
  });

  test('reading the room leaves the replies unread, reading the thread '
      'does not', () async {
    _account.threadUnread.markFollowed(lunchThread);
    await receiveReplies();

    await _account.receiveRead(r'$1');
    expect(_account.badge, 2);

    await _account.receiveRead(r'$reply2', threadId: r'$lunch');
    expect(_account.badge, 0);
  });

  test('"Mark as read" on another device reads the threads too', () async {
    _account.threadUnread.markFollowed(lunchThread);
    await receiveReplies();

    await _account.receiveRead(r'$reply2', threadId: null);

    expect(_account.badge, 0);
  });
}
