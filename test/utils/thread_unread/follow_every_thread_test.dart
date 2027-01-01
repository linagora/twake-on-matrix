import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/model/thread/thread_prefs.dart';
import 'package:twake_chat/domain/model/thread/thread_unread_state.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

import '../../data/datasource_impl/thread/thread_account.dart';
import '../every_message_badge/stored_account.dart';

/// "Follow every thread" (`follow_all_threads` of
/// `app.twake.chat.room_notification_prefs`), as `resolveThreadFollow` of the
/// web: a thread without an explicit choice is followed when the user took
/// part in it or when its room has the option. Read each time, never written
/// as the choice of a thread.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late bool threadsFlagBefore;
  setUp(() async {
    threadsFlagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    SharedPreferences.setMockInitialValues({});
    _account = await _openAccount();
  });
  tearDown(() => AppConfig.threadsEnabled = threadsFlagBefore);

  group('the unread count', _countTests);
  group('an explicit choice wins', _choiceTests);
  group('turned off', _turnedOffTests);
  group('with "Badge every new message"', _bothOptionsTests);
  group('the followed threads of the Activity', _listedThreadsTests);
  group('once the app opened again', _restartTests);
  group('what does not change', _unchangedTests);
}

late StoredAccount _account;

ThreadUnreadStore get _store => _account.threadUnread;

const _followEveryThread = {RoomOption.followEveryThread};

/// The user wrote in neither the lunch thread nor the release one.
Future<StoredAccount> _openAccount() async {
  final account = await StoredAccount.open();
  for (final thread in [lunchThread, releaseThread]) {
    account.server.answer(
      ServerRoute.get('rooms/$teamRoomId/event/${thread.rootEventId}'),
      message(thread.rootEventId),
    );
  }
  await account.receiveInTeam([message(r'$read')]);
  return account;
}

/// The server counts 4 unread replies in the lunch thread, 1 a mention.
Future<void> _lunchUnread([StoredAccount? account]) async {
  (account ?? _account).threadUnread.apply(
    const SyncThreadUpdate(
      counts: {
        teamRoomId: {r'$lunch': (notificationCount: 4, highlightCount: 1)},
      },
      leftRoomIds: [],
    ),
  );
  await pumpEventQueue();
}

Future<void> _choose(WirePref pref) =>
    _account.receiveAccountData('app.twake.chat.thread_prefs', {
      'threads': [prefEntry(lunchThread, pref)],
    });

void _countTests() {
  test('a thread the user never wrote in counts all its replies', () async {
    await _account.receiveTeamOptions(_followEveryThread);

    await _lunchUnread();

    expect(_account.badge, 4);
    expect(_store.isFollowed(lunchThread), isTrue);
  });

  test('without the option, it counts its mentions only', () async {
    await _account.receiveTeamOptions({});

    await _lunchUnread();

    expect(_account.badge, 1);
  });

  test('turned on from the web, the threads that were there count at once, '
      'and the lists are told', () async {
    await _lunchUnread();
    var told = 0;
    _store.addListener(() => told++);

    await _account.receiveTeamOptions(_followEveryThread);

    expect(_account.badge, 4);
    expect(told, isPositive);
  });
}

void _choiceTests() {
  setUp(() async {
    await _account.receiveTeamOptions(_followEveryThread);
    await _lunchUnread();
  });

  test('unfollowed: its mentions only', () async {
    await _choose(WirePref.unfollow);

    expect(_account.badge, 1);
    expect(_store.isFollowed(lunchThread), isFalse);
  });

  test('muted: nothing, and it stays followed', () async {
    await _choose(WirePref.mute);

    expect(_account.badge, 0);
    expect(
      _store.followOf(lunchThread),
      const ThreadFollow(isFollowing: true, isMuted: true),
    );
  });
}

void _turnedOffTests() {
  setUp(() async {
    await _account.receiveTeamOptions(_followEveryThread);
    await _lunchUnread();
  });

  test('a thread followed by the option alone is no more', () async {
    await _account.receiveTeamOptions({});

    expect(_account.badge, 1);
    expect(_store.followedThreads, isEmpty);
  });

  test('a thread the user chose to follow stays followed', () async {
    await _choose(WirePref.follow);

    await _account.receiveTeamOptions({});

    expect(_account.badge, 4);
  });

  test('a thread the user wrote in meanwhile stays followed', () async {
    await _account.receiveInTeam([
      {...reply(r'$mine'), 'sender': threadOwner},
    ]);

    await _account.receiveTeamOptions({});

    expect(_account.badge, 4);
  });
}

void _bothOptionsTests() {
  setUp(() async {
    await _account.receiveRead(r'$read');
    await _account.receiveLevel(RoomLevel.nothing);
  });

  Future<void> receiveReplies() => _account.receiveInTeam([
    message(r'$1'),
    reply(r'$reply1'),
    reply(r'$reply2'),
    reply(r'$reply3', root: r'$release'),
  ]);

  test('at Nothing, the replies of every thread count', () async {
    await _account.receiveTeamOptions(RoomOption.values.toSet());

    await receiveReplies();

    expect(_account.badge, 4);
  });

  test('but those of a thread unfollowed or muted', () async {
    await _account.receiveTeamOptions(RoomOption.values.toSet());
    await receiveReplies();

    for (final pref in [WirePref.unfollow, WirePref.mute]) {
      await _choose(pref);

      expect(_account.badge, 2, reason: pref.name);
    }
  });

  test('"Follow every thread" alone counts nothing at Nothing', () async {
    await _account.receiveTeamOptions(_followEveryThread);

    await receiveReplies();

    expect(_account.badge, 0);
  });

  test('"Follow every thread" turned off leaves the main timeline', () async {
    await _account.receiveTeamOptions(RoomOption.values.toSet());
    await receiveReplies();

    await _account.receiveTeamOptions({RoomOption.badgeEveryMessage});

    expect(_account.badge, 1);
  });
}

void _listedThreadsTests() {
  Future<void> receiveReplies() => _account.receiveInTeam([
    reply(r'$reply1'),
    reply(r'$reply2', root: r'$release'),
  ]);

  test('a reply received live lists its thread, read or not', () async {
    await _account.receiveTeamOptions(_followEveryThread);

    await receiveReplies();

    expect(_store.followedThreads, {lunchThread, releaseThread});
  });

  test('without the option, none is listed', () async {
    await receiveReplies();

    expect(_store.followedThreads, isEmpty);
  });

  test('a thread unfollowed or muted is not listed', () async {
    await _account.receiveTeamOptions(_followEveryThread);
    await receiveReplies();

    for (final pref in [WirePref.unfollow, WirePref.mute]) {
      await _choose(pref);

      expect(_store.followedThreads, {releaseThread}, reason: pref.name);
    }
  });

  test('a thread with unread replies the app does not hold is '
      'listed', () async {
    await _account.receiveTeamOptions(_followEveryThread);

    await _lunchUnread();

    expect(_store.followedThreads, {lunchThread});
  });
}

void _restartTests() {
  test('the saved counts are those of every thread', () async {
    await _account.receiveTeamOptions(_followEveryThread);
    await _lunchUnread();
    // The store saves at most once a second.
    await Future<void>.delayed(const Duration(milliseconds: 1200));

    final reopened = await _account.reopen();

    expect(reopened.badge, 4);
  });

  test('with both options, the stored replies count', () async {
    await _account.receiveRead(r'$read');
    await _account.receiveLevel(RoomLevel.nothing);
    await _account.receiveTeamOptions(RoomOption.values.toSet());
    await _account.receiveInTeam([message(r'$1'), reply(r'$reply1')]);

    final reopened = await _account.reopen();

    expect(reopened.badge, 2);
  });

  test('the threads stored on the device are listed', () async {
    await _account.receiveTeamOptions(_followEveryThread);
    await _account.receiveInTeam([reply(r'$reply1'), reply(r'$reply2')]);

    final reopened = await _account.reopen();

    expect(reopened.threadUnread.followedThreads, {lunchThread});
    expect(
      reopened.threadUnread.latestReplyOf(lunchThread)?.eventId,
      r'$reply2',
    );
  });

  test('the threads stored before the option are listed once it is '
      'on', () async {
    await _account.receiveInTeam([reply(r'$reply1')]);
    final reopened = await _account.reopen();
    expect(reopened.threadUnread.followedThreads, isEmpty);
    var told = 0;
    reopened.threadUnread.addListener(() => told++);

    await reopened.receiveTeamOptions(_followEveryThread);

    expect(reopened.threadUnread.followedThreads, {lunchThread});
    expect(told, isPositive);
  });
}

void _unchangedTests() {
  test('another account with the same room keeps its own follows', () async {
    final other = await _openAccount();
    await _lunchUnread(other);

    await _account.receiveTeamOptions(_followEveryThread);

    expect(other.badge, 1);
  });

  test('another room follows as before', () async {
    await _account.receiveAccountData(
      'app.twake.chat.room_notification_prefs',
      {
        'rooms': {
          '!other:example.org': {'follow_all_threads': true},
        },
      },
    );

    await _lunchUnread();

    expect(_account.badge, 1);
  });

  test('the option writes nothing on the server', () async {
    await _account.receiveTeamOptions(_followEveryThread);
    await _lunchUnread();
    await _account.receiveInTeam([reply(r'$reply1')]);

    expect(
      _account.server.calls.where((call) => call.method != 'GET'),
      isEmpty,
    );
  });

  /// The notifications ask it: they stay those of the threads the user wrote
  /// in or chose.
  test('taking part is still asked of the server, and answered as '
      'before', () async {
    await _account.receiveTeamOptions(_followEveryThread);

    await _lunchUnread();

    expect(await _store.followOnceKnown(lunchThread), isFalse);
  });

  test('the threads turned off: nothing is followed nor counted', () async {
    AppConfig.threadsEnabled = false;
    await _account.receiveInTeam([reply(r'$reply1')]);

    await _account.receiveTeamOptions(_followEveryThread);

    expect(_store.followedThreads, isEmpty);
    expect(_account.badge, 0);
  });

  test('the follows go with the session', () async {
    await _account.receiveTeamOptions(_followEveryThread);
    await _account.receiveInTeam([reply(r'$reply1')]);

    await _store.clear();

    expect(_store.followedThreads, isEmpty);
  });
}
