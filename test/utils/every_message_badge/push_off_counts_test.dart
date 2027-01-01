import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.dart';
import 'package:twake_chat/data/datasource_impl/activity/activity_datasource_impl.dart';
import 'package:twake_chat/data/datasource_impl/spaces/room_list_entry_mapper.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';
import 'package:twake_chat/domain/model/thread/thread_unread_state.dart';
import 'package:twake_chat/presentation/mixins/chat_list_item_mixin.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'package:twake_chat/widgets/unread_rooms_badge.dart';

import '../../data/datasource_impl/thread/thread_account.dart';
import 'server_push_rules.dart';
import 'stored_account.dart';

class _ChatRow with ChatListItemMixin {}

typedef _Shown = ({
  int row,
  int mentions,
  bool mentionMark,
  int total,
  (int, int) spaceRow,
  int activity,
  int lunchThread,
});

extension on StoredAccount {
  (int, int) get badgeAndMentions => (badge, team.highlightCountWithThreads);

  Future<_Shown> shown() async {
    final entry = roomListEntriesOf(
      [team],
      directChats: const {},
      assistantConsent: const RoomAssistantConsentReader(),
    ).single;
    final activity = ActivityDatasourceImpl(this, threadUnread: threadUnread);
    return (
      row: badge,
      mentions: team.highlightCountWithThreads,
      mentionMark: _ChatRow().showsMentionMarker(
        team,
        waitingAssistantRequests: 0,
      ),
      total: UnreadRoomsBadge.countNotifications(this, (_) => true),
      spaceRow: (entry.unreadCount, entry.mentionCount),
      activity: await activity.watchUnreadMentionCount().first,
      lunchThread: threadUnread.unreadCount(lunchThread),
    );
  }

  Future<void> receiveServerThreads(Map<String, ThreadCounts> counts) async {
    threadUnread.apply(
      SyncThreadUpdate(counts: {teamRoomId: counts}, leftRoomIds: const []),
    );
    await counted();
  }
}

late StoredAccount _account;

Future<StoredAccount> _openRead() async {
  final account = await StoredAccount.open();
  account.server.answer(lunchRootLookup, message(r'$lunch'));
  await account.receiveMembers({threadOwner: 'Alice', bob: 'Bob'});
  await account.receiveInTeam([message(r'$read')]);
  await account.receiveRead(r'$read');
  return account;
}

Future<void> _turnPushesOff([RoomLevel level = RoomLevel.all]) =>
    _account.receiveLevel(level, pushesOff: true);

final _twoMessagesAndMention = [
  message(r'$1'),
  mentioning(message(r'$mention')),
  message(r'$2'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late bool threadsFlagBefore;
  setUp(() async {
    threadsFlagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    SharedPreferences.setMockInitialValues({});
    _account = await _openRead();
  });
  tearDown(() => AppConfig.threadsEnabled = threadsFlagBefore);

  group(
    'every place shows what the server counts with the pushes on',
    _parityTests,
  );
  group('the count follows', _liveTests);
  group('the count belongs to the account', _sessionTests);
  group('with the server counts', _serverCountTests);
  group('what is counted', _countedTests);
  group('the other push rules', _otherRulesTests);
  group('the phone stays silent', _silenceTests);
}

typedef _ServerCounts = ({
  ThreadCounts main,
  Map<String, ThreadCounts> threads,
});

const _countsByLevel = <RoomLevel, _ServerCounts>{
  RoomLevel.all: (
    main: (notificationCount: 3, highlightCount: 1),
    threads: {
      r'$lunch': (notificationCount: 2, highlightCount: 1),
      r'$release': (notificationCount: 1, highlightCount: 0),
    },
  ),
  RoomLevel.mentionsOnly: (
    main: (notificationCount: 1, highlightCount: 1),
    threads: {r'$lunch': (notificationCount: 1, highlightCount: 1)},
  ),
  RoomLevel.nothing: (
    main: (notificationCount: 0, highlightCount: 0),
    threads: {},
  ),
};

void _parityTests() {
  final events = [
    ..._twoMessagesAndMention,
    reply(r'$lunch1'),
    mentioning(reply(r'$lunch2')),
    reply(r'$release1', root: r'$release'),
  ];

  Future<_Shown> withPushesOn(RoomLevel level) async {
    final account = await _openRead();
    account.threadUnread.markFollowed(releaseThread);
    await account.receiveLevel(level);
    final counts = _countsByLevel[level]!;
    await account.receiveInTeam(
      events,
      notified: counts.main.notificationCount,
      highlighted: counts.main.highlightCount,
    );
    await account.receiveServerThreads(counts.threads);
    return account.shown();
  }

  const rows = {
    RoomLevel.all: (5, 2),
    RoomLevel.mentionsOnly: (2, 2),
    RoomLevel.nothing: (0, 0),
  };

  for (final MapEntry(key: level, value: row) in rows.entries) {
    test('at ${level.name}', () async {
      _account.threadUnread.markFollowed(releaseThread);
      await _turnPushesOff(level);

      await _account.receiveInTeam(events);

      final shown = await _account.shown();
      expect((shown.row, shown.mentions), row);
      expect(shown, await withPushesOn(level));
    });
  }
}

void _liveTests() {
  setUp(() async {
    await _turnPushesOff();
    await _account.receiveInTeam(_twoMessagesAndMention);
  });

  test('the room read up to a message, then to the last one', () async {
    await _account.receiveRead(r'$1');
    expect(_account.badgeAndMentions, (2, 1));

    await _account.receiveRead(r'$mention');
    expect(_account.badgeAndMentions, (1, 0));

    await _account.receiveRead(r'$2');
    expect(_account.badgeAndMentions, (0, 0));
  });

  test('the mention deleted', () async {
    await _account.receiveInTeam([redactionOf(r'$mention')]);

    expect(_account.badgeAndMentions, (2, 0));
  });

  test('the pushes turned on again on another device', () async {
    await _account.receiveLevel(RoomLevel.all);

    expect(_account.badgeAndMentions, (0, 0));
  });

  test('the level changed to Mentions only on another device', () async {
    var told = 0;
    _account.threadUnread.addListener(() => told++);

    await _turnPushesOff(RoomLevel.mentionsOnly);

    expect(_account.badgeAndMentions, (1, 1));
    expect(told, isPositive);
  });

  test('the thread read', () async {
    await _account.receiveInTeam([mentioning(reply(r'$lunch1'))]);
    expect(_account.badgeAndMentions, (4, 2));

    await _account.receiveRead(r'$lunch1', threadId: r'$lunch');
    expect(_account.badgeAndMentions, (3, 1));
  });
}

void _sessionTests() {
  setUp(() async {
    await _turnPushesOff();
    await _account.receiveInTeam(_twoMessagesAndMention);
  });

  test('opened again, it counts the same', () async {
    final reopened = await _account.reopen();

    expect(reopened.badgeAndMentions, (3, 1));
  });

  test('another account in the same room keeps its own', () async {
    final other = await _openRead();
    await other.receiveLevel(RoomLevel.all);
    await other.receiveInTeam(_twoMessagesAndMention);

    expect(other.badgeAndMentions, (0, 0));
    expect(_account.badgeAndMentions, (3, 1));
  });

  test('signed out, it counts nothing', () async {
    await _account.threadUnread.clear();

    expect(_account.badgeAndMentions, (0, 0));
  });
}

void _serverCountTests() {
  test('a room without the rule shows them alone', () async {
    await _account.receiveLevel(RoomLevel.all);

    await _account.receiveInTeam(_twoMessagesAndMention, notified: 2);

    expect(_account.badgeAndMentions, (2, 0));
  });

  test('the messages counted before the rule count once', () async {
    await _account.receiveLevel(RoomLevel.all);
    await _account.receiveInTeam(
      [mentioning(message(r'$mention')), mentioning(reply(r'$lunch1'))],
      notified: 1,
      highlighted: 1,
    );
    await _account.receiveServerThreads({
      r'$lunch': (notificationCount: 1, highlightCount: 1),
    });

    await _turnPushesOff();

    expect(_account.badgeAndMentions, (2, 2));
  });

  test('the messages received after the rule is off count once', () async {
    await _turnPushesOff();
    await _account.receiveInTeam([mentioning(message(r'$1'))]);
    await _account.receiveLevel(RoomLevel.all);

    await _account.receiveInTeam(
      [mentioning(message(r'$2'))],
      notified: 1,
      highlighted: 1,
    );

    expect(_account.badgeAndMentions, (1, 1));
  });
}

void _countedTests() {
  setUp(_turnPushesOff);

  test('with "Badge every new message", a mention counts once and keeps '
      'its mark', () async {
    await _account.receiveBadgeEveryMessage(true);
    await _turnPushesOff(RoomLevel.mentionsOnly);

    await _account.receiveInTeam(_twoMessagesAndMention);

    expect(_account.badgeAndMentions, (3, 1));
  });

  test('no edit, member change nor own message', () async {
    await _account.receiveInTeam([
      message(r'$mine', sender: threadOwner),
      mentioning(message(r'$1')),
      mentioning(
        message(
          r'$edit',
          relatesTo: {'rel_type': 'm.replace', 'event_id': r'$1'},
        ),
      ),
      {
        ...message(r'$join', type: EventTypes.RoomMember),
        'state_key': bob,
        'content': {'membership': 'join'},
      },
    ]);

    expect(_account.badgeAndMentions, (1, 1));
  });

  test('an encrypted message is a mention once the app reads it', () async {
    await _account.receiveInTeam([
      message(r'$secret', type: EventTypes.Encrypted),
    ]);
    expect(_account.badgeAndMentions, (1, 0));

    await _account.decrypt(mentioning(message(r'$secret')));

    expect(_account.badgeAndMentions, (1, 1));
  });

  test('a muted thread has none', () async {
    await _account.receiveAccountData('app.twake.chat.thread_prefs', {
      'threads': [
        {'roomId': teamRoomId, 'threadId': r'$lunch', 'pref': 'mute'},
      ],
    });

    await _account.receiveInTeam([mentioning(reply(r'$lunch1'))]);

    expect(_account.badgeAndMentions, (0, 0));
  });

  test('after a gap, only the messages the app holds', () async {
    await _account.receiveInTeam(_twoMessagesAndMention);

    await _account.receiveInTeam([message(r'$late')], afterGap: true);

    expect(_account.badgeAndMentions, (1, 0));
  });
}

void _otherRulesTests() {
  Map<String, Object?> namingAlice(String id, {bool listsMentions = false}) => {
    ...message(id),
    'content': {
      'msgtype': 'm.text',
      'body': 'Alice said so',
      if (listsMentions) 'm.mentions': <String, Object?>{},
    },
  };

  test('the name of the user is a mention, unless the message lists its '
      'mentions', () async {
    await _turnPushesOff();
    await _account.receiveInTeam([
      namingAlice(r'$old'),
      namingAlice(r'$new', listsMentions: true),
    ]);
    expect(_account.team.highlightCountWithThreads, 1);

    final reopened = await _account.reopen();

    expect(reopened.team.highlightCountWithThreads, 1);
  });

  for (final (joined, badge) in [(30, 1), (2, 0)]) {
    test('with Direct chats off, a room of $joined members shows '
        '$badge', () async {
      await _account.receiveMembers({
        threadOwner: 'Alice',
        bob: 'Bob',
      }, joined: joined);
      await _account.receiveLevel(
        RoomLevel.all,
        pushesOff: true,
        underride: ServerPushRules.underrideWithDirectChatsOff,
      );

      await _account.receiveInTeam([message(r'$1')]);

      expect(_account.badge, badge);
    });
  }
}

void _silenceTests() {
  test('no message notifies and no push rule is written', () async {
    final notified = <Event>[];
    _account.onNotification.stream.listen(notified.add);
    await _turnPushesOff();

    await _account.receiveInTeam(_twoMessagesAndMention);

    expect(_account.badge, 3);
    expect(notified, isEmpty);
    expect(_account.team.notificationCount, 0);
    expect(_account.server.callsTo(const ServerRoute.put('pushrules')), []);
    expect(_account.server.callsTo(const ServerRoute.delete('pushrules')), []);
  });
}
