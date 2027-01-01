import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/data/datasource_impl/activity/activity_missed_calls.dart';
import 'package:twake_chat/data/repository/activity/activity_repository.provider.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';

import '../../../providers/fake_active_account.dart';
import '../../datasource_impl/thread/thread_account.dart';
import 'activity_sync_events.dart';

/// #4159, as Twake Space Chat does (its D577): a ring of someone else that
/// mentions the user, over, neither answered nor declined on any device, is a
/// missed call. It has a row, and counts once in the badge until read, whatever
/// the server counted for its rings.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late bool threadsFlagBefore;
  setUp(() async {
    threadsFlagBefore = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    SharedPreferences.setMockInitialValues({});
    await _openAccount();
  });
  tearDown(() => AppConfig.threadsEnabled = threadsFlagBefore);

  group('a missed call', _missedTests);
  group('not a missed call', _notMissedTests);
  group('rings of one call', _oneCallTests);
  group('read', _readTests);
  group('stored before the app starts', _storedTests);
  group('a later call', _laterCallTests);
}

late ThreadAccount _account;
late ProviderContainer _container;

const _dan = '@dan:example.org';
final _now = DateTime.fromMillisecondsSinceEpoch(
  DateTime.now().millisecondsSinceEpoch,
);

DateTime _ago(Duration ago) => _now.subtract(ago);

const _callAgo = Duration(minutes: 10);

Future<void> _openAccount({
  List<Map<String, Object?>> storedTimeline = const [],
}) async {
  _account = ThreadAccount(
    RecordingHomeserver(),
    storedTimeline: storedTimeline,
  );
  await _account.receiveRoomState(const []);
  await _account.receiveSync({
    'account_data': {
      'events': [_pushRules()],
    },
  });
  _container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [...activeAccountOverrides(_account), fastActivityRate],
  );
  addTearDown(_container.dispose);
}

/// The default rules of the spec a ring goes through, and the one of Twake.
Map<String, Object?> _pushRules({
  bool muted = false,
  bool doNotDisturb = false,
}) => {
  'type': 'm.push_rules',
  'content': {
    'global': {
      'override': [
        if (doNotDisturb) _rule('.m.rule.master', const [], const []),
        if (muted) _rule(teamRoomId, const [], const []),
        _rule('.m.rule.is_user_mention', _highlight, [
          {
            'kind': 'event_property_contains',
            'key': r'content.m\.mentions.user_ids',
            'value': threadOwner,
          },
        ]),
      ],
      'underride': [
        _rule(
          'app.twake.chat.call_ring',
          const ['notify'],
          [
            {
              'kind': 'event_match',
              'key': 'type',
              'pattern': RtcNotificationContent.eventType,
            },
          ],
        ),
      ],
    },
  },
};

const List<Object> _highlight = [
  'notify',
  {'set_tweak': 'highlight'},
];

Map<String, Object?> _rule(
  String id,
  List<Object> actions,
  List<Map<String, Object?>> conditions,
) => {
  'rule_id': id,
  'default': false,
  'enabled': true,
  'actions': actions,
  'conditions': conditions,
};

Map<String, Object?> _ring({
  String id = r'$ring',
  String sender = _dan,
  Duration ago = _callAgo,
  List<String> mentioned = const [threadOwner],
}) => callNotificationEvent(
  id: id,
  sender: sender,
  at: _ago(ago),
  ring: true,
  mentioned: mentioned,
);

/// [userId] joined the call on [deviceId], or left it.
Map<String, Object?> _membership(
  String userId, {
  required Duration ago,
  String deviceId = 'DEVICE',
  bool isIn = true,
}) => {
  'type': CallEventTypes.callMember,
  'state_key': '_${userId}_$deviceId',
  'sender': userId,
  'event_id': '\$member_${userId}_${deviceId}_${ago.inMilliseconds}',
  'origin_server_ts': _ago(ago).millisecondsSinceEpoch,
  'content': isIn
      ? {'application': 'm.call', 'device_id': deviceId}
      : <String, Object?>{},
};

Map<String, Object?> _related(
  String type, {
  required String sender,
  Map<String, Object?> content = const {},
}) => {
  'type': type,
  'sender': sender,
  'event_id': '\$$type',
  'origin_server_ts': _ago(const Duration(minutes: 9)).millisecondsSinceEpoch,
  'content': {
    ...content,
    'm.relates_to': {'rel_type': 'm.reference', 'event_id': r'$ring'},
  },
};

/// A sync of the team room; the server counts [highlights] mentions.
Future<void> _sync(List<Map<String, Object?>> timeline, {int highlights = 1}) =>
    _account.receiveSync({
      'rooms': {
        'join': {
          teamRoomId: {
            'state': {
              'events': [
                teamNameEvent,
                memberEvent((id: _dan, name: 'Dan Brown')),
              ],
            },
            'timeline': {'events': timeline, 'limited': false},
            'unread_notifications': {
              'notification_count': 1,
              'highlight_count': highlights,
            },
          },
        },
      },
    });

/// What the tab and its badge show after [timeline].
Future<({List<ActivityItem> calls, int badge})> _after([
  List<Map<String, Object?>>? timeline,
  int highlights = 1,
]) async {
  _watch();
  if (timeline != null) await _sync(timeline, highlights: highlights);
  return _shown();
}

final List<List<ActivityItem>> _lists = [];
final List<int> _badges = [];

void _watch() {
  _lists.clear();
  _badges.clear();
  final repository = _container
      .listen(activityRepositoryProvider, (_, _) {})
      .read();
  final items = repository.watchActivity().listen(_lists.add);
  final badge = repository.watchUnreadMentionCount().listen(_badges.add);
  addTearDown(items.cancel);
  addTearDown(badge.cancel);
}

Future<({List<ActivityItem> calls, int badge})> _shown() async {
  await settle(_lists);
  await settle(_badges);
  final calls = _lists.last.where((i) => i.kind == ActivityKind.missedCall);
  return (calls: calls.toList(), badge: _badges.last);
}

Future<void> _expectNone(
  List<Map<String, Object?>> timeline, {
  int highlights = 1,
}) async {
  final shown = await _after(timeline, highlights);

  expect(shown.calls, isEmpty);
  expect(shown.badge, 0);
}

/// The device holds a ring it decrypted: the server could not read whom it
/// mentions, and counts no mention.
Future<void> _openWithEncryptedRing() async {
  await _openAccount(
    storedTimeline: [
      {
        ..._ring(),
        'original_source': {
          ..._ring(),
          'type': EventTypes.Encrypted,
          'content': {'algorithm': AlgorithmTypes.megolmV1AesSha2},
        },
      },
    ],
  );
  await _sync(const [], highlights: 0);
}

void _missedTests() {
  test('has a row: who called, where, when, and counts once', () async {
    final shown = await _after([_ring()]);

    final call = shown.calls.single;
    expect(call.authorName, 'Dan Brown');
    expect(call.roomName, 'Team');
    expect(call.time, sameInstant(_ago(_callAgo)));
    expect(call.unreadCount, 1);
    expect(call.eventId, isNull, reason: 'the chat shows no ring');
    expect(shown.badge, 1);
  });

  test('counts beside the other mentions of the room', () async {
    final shown = await _after([_ring()], 3);

    expect(shown.badge, 3);
  });

  test('shows once its ring ends, without another sync', () async {
    final ringing = {..._ring(ago: Duration.zero)};
    final startedAt = DateTime.now();
    ringing['origin_server_ts'] = startedAt.millisecondsSinceEpoch;
    ringing['content'] = {
      ...ringing['content']! as Map<String, Object?>,
      'lifetime': 1500,
    };
    final before = await _after([ringing]);
    expect(before.calls, isEmpty);
    expect(before.badge, 0);

    await Future<void>.delayed(
      startedAt
          .add(const Duration(milliseconds: 1700))
          .difference(DateTime.now()),
    );

    final after = await _shown();
    expect(after.calls, hasLength(1));
    expect(after.badge, 1);
  });

  test('is one as soon as the caller left, the ring not over', () async {
    final shown = await _after([
      _ring(ago: const Duration(seconds: 2)),
      _membership(_dan, ago: const Duration(seconds: 1), isIn: false),
    ]);

    expect(shown.calls, hasLength(1));
  });

  test('from an encrypted ring stored on the device, which the server does '
      'not count', () async {
    await _openWithEncryptedRing();

    final shown = await _after();

    expect(shown.calls, hasLength(1));
    expect(shown.badge, 1);
  });

  test('with « Do not disturb » on, when the server counts nothing', () async {
    await _account.receiveSync({
      'account_data': {
        'events': [_pushRules(doNotDisturb: true)],
      },
    });

    final shown = await _after([_ring()], 0);

    expect(shown.calls, hasLength(1));
    expect(shown.badge, 1);
  });

  test('opens at the line its caller left in the chat', () async {
    final shown = await _after([
      _ring(),
      _related(
        CallEventTypes.callLine,
        sender: _dan,
        content: {'intent': 'video', 'started_ts': 1, 'ended_ts': 2},
      ),
    ]);

    expect(shown.calls.single.eventId, '\$${CallEventTypes.callLine}');
    expect(shown.calls.single.isVideoCall, isTrue);
  });
}

void _notMissedTests() {
  for (final device in ['DEVICE', 'OTHER']) {
    test('answered on $device, then left', () async {
      await _expectNone([
        _ring(),
        _membership(
          threadOwner,
          deviceId: device,
          ago: const Duration(minutes: 9),
        ),
        _membership(
          threadOwner,
          deviceId: device,
          ago: const Duration(minutes: 5),
          isIn: false,
        ),
      ]);
    });
  }

  test('the user is in the call on another device', () async {
    await _expectNone([
      _ring(),
      _membership(
        threadOwner,
        deviceId: 'OTHER',
        ago: const Duration(minutes: 9),
      ),
    ]);
  });

  test('declined, on any device', () async {
    await _expectNone([
      _ring(),
      _related(CallEventTypes.callDecline, sender: threadOwner),
    ]);
  });

  test('a call of the user', () async {
    await _expectNone([_ring(sender: threadOwner)], highlights: 0);
  });

  test('still ringing', () async {
    await _expectNone([_ring(ago: Duration.zero)]);
  });

  test('a ring that mentions nobody', () async {
    await _expectNone([_ring(mentioned: const [])], highlights: 0);
  });

  test('a group call that goes on', () async {
    await _expectNone([
      _membership(_dan, ago: const Duration(minutes: 11)),
      _ring(),
    ]);
  });

  test('in a muted room', () async {
    await _account.receiveSync({
      'account_data': {
        'events': [_pushRules(muted: true)],
      },
    });

    await _expectNone([_ring()], highlights: 0);
  });
}

void _oneCallTests() {
  test('are one row and count once', () async {
    final shown = await _after([
      _ring(),
      _ring(id: r'$again', ago: const Duration(minutes: 9, seconds: 50)),
    ], 2);

    expect(shown.calls, hasLength(1));
    expect(shown.badge, 1);
  });

  test('past the lifetime of the first are two calls', () async {
    final shown = await _after([
      _ring(),
      _ring(id: r'$later', ago: const Duration(minutes: 5)),
    ], 2);

    expect(shown.calls, hasLength(2));
    expect(shown.badge, 2);
  });
}

/// The own receipt of the main timeline on [eventId], sent [ago].
void _readUpTo(Duration ago, {String eventId = r'$not_stored'}) =>
    _account.getRoomById(teamRoomId)!.receiptState = LatestReceiptState(
      global: LatestReceiptStateForTimeline.empty(),
      mainThread: LatestReceiptStateForTimeline.empty()
        ..latestOwnReceipt = LatestReceiptStateData(
          eventId,
          _ago(ago).millisecondsSinceEpoch,
        ),
    );

Map<String, Object?> _message(Duration ago) =>
    messageEvent((id: r'$message', sender: _dan, body: 'hi', at: _ago(ago)));

void _readTests() {
  test('a missed call keeps its row and counts no more', () async {
    expect((await _after([_ring()])).badge, 1);

    _readUpTo(const Duration(minutes: 1));
    await _sync(const [], highlights: 0);

    final shown = await _shown();
    expect(shown.calls.single.unreadCount, 0);
    expect(shown.badge, 0);
  });

  test('an encrypted one counts no more', () async {
    await _openWithEncryptedRing();
    expect((await _after()).badge, 1);

    _readUpTo(const Duration(minutes: 1));
    await _sync(const [], highlights: 0);

    final shown = await _shown();
    expect(shown.calls.single.unreadCount, 0);
    expect(shown.badge, 0);
  });

  test('a receipt older than the call leaves it unread', () async {
    _readUpTo(const Duration(minutes: 20));

    final shown = await _after([_ring()]);

    expect(shown.calls.single.unreadCount, 1);
    expect(shown.badge, 1);
  });

  test('a receipt sent after the call, on a message synced before it, leaves '
      'it unread', () async {
    await _sync([_message(const Duration(minutes: 20))], highlights: 0);
    _readUpTo(const Duration(minutes: 1), eventId: r'$message');

    final shown = await _after([_ring()]);

    expect(shown.calls.single.unreadCount, 1);
    expect(shown.badge, 1);
  });

  test('a receipt on a message synced after the call reads it', () async {
    await _sync([_ring(), _message(const Duration(minutes: 2))]);
    _readUpTo(const Duration(minutes: 1), eventId: r'$message');

    final shown = await _after(const [], 0);

    expect(shown.calls.single.unreadCount, 0);
    expect(shown.badge, 0);
  });
}

/// The app starts with [timeline] stored, oldest first.
Future<({List<ActivityItem> calls, int badge})> _restoredFrom(
  List<Map<String, Object?>> timeline, {
  required int highlights,
}) async {
  await _openAccount(storedTimeline: timeline);
  await _sync(const [], highlights: highlights);
  return _after();
}

void _storedTests() {
  test('closed while the rooms load, it listens to nothing', () async {
    final missedCalls = ActivityMissedCalls(_account)
      ..dispose()
      ..start();

    await _sync([_ring()]);

    expect(await missedCalls.read(), isEmpty);
  });

  test('every missed call is found', () async {
    final shown = await _restoredFrom([
      _ring(),
      _ring(id: r'$later', ago: const Duration(minutes: 5)),
    ], highlights: 2);

    expect(shown.calls, hasLength(2));
    expect(shown.badge, 2);
  });

  test('a declined call is not missed', () async {
    final shown = await _restoredFrom([
      _ring(),
      _related(CallEventTypes.callDecline, sender: threadOwner),
    ], highlights: 1);

    expect(shown.calls, isEmpty);
    expect(shown.badge, 0);
  });

  test('a missed call is found behind the line of its caller', () async {
    final shown = await _restoredFrom([
      _ring(),
      _related(
        CallEventTypes.callLine,
        sender: _dan,
        content: {'intent': 'audio', 'started_ts': 1, 'ended_ts': 2},
      ),
    ], highlights: 1);

    expect(shown.calls.single.eventId, '\$${CallEventTypes.callLine}');
  });
}

void _laterCallTests() {
  const before = Duration(minutes: 20);

  test('declined leaves the earlier one missed', () async {
    final shown = await _after([
      _ring(id: r'$before', ago: before),
      _ring(),
      _related(CallEventTypes.callDecline, sender: threadOwner),
    ], 2);

    expect(shown.calls.single.time, sameInstant(_ago(before)));
    expect(shown.badge, 1);
  });

  test('rung again after a decline is missed', () async {
    final shown = await _after([
      _ring(ago: const Duration(minutes: 9, seconds: 10)),
      _related(CallEventTypes.callDecline, sender: threadOwner),
      _ring(id: r'$again', ago: const Duration(minutes: 8, seconds: 50)),
    ], 2);

    expect(shown.calls, hasLength(1));
    expect(shown.badge, 1);
  });

  test('answered clears the earlier ones of the room, as the web '
      'does', () async {
    await _expectNone([
      _ring(id: r'$before', ago: before),
      _ring(),
      _membership(threadOwner, ago: const Duration(minutes: 9), isIn: false),
    ], highlights: 2);
  });
}
