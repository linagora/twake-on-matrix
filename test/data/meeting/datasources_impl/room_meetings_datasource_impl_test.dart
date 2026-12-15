import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.dart';
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.provider.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/exceptions/room_meetings_exception.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

import '../../../fake_client.dart';
import '../../datasource_impl/thread/thread_account.dart';

const _pointedId = r'$card';

Map<String, Object?> _card([String title = 'Roadmap review']) => {
  'title': title,
  'start': '2026-12-15T09:00:00Z',
  'end': '2026-12-15T10:00:00Z',
  'all_day': false,
};

StrippedStateEvent _link(String key, Map<String, Object?> content) =>
    StrippedStateEvent(
      type: Meeting.contentKey,
      stateKey: key,
      content: content,
      senderId: '@other:example.org',
    );

StrippedStateEvent _encryption() => StrippedStateEvent(
  type: EventTypes.Encryption,
  stateKey: '',
  content: const {'algorithm': 'm.megolm.v1.aes-sha2'},
  senderId: '@other:example.org',
);

Map<String, Object?> _message({
  Map<String, Object?>? content,
  String id = _pointedId,
  Map<String, Object?> unsigned = const {},
  String type = EventTypes.Message,
}) => {
  'type': type,
  'event_id': id,
  'sender': '@other:example.org',
  'origin_server_ts': 2,
  'room_id': teamRoomId,
  'content':
      content ??
      {
        'msgtype': 'm.text',
        'body': 'Roadmap review',
        Meeting.contentKey: _card(),
      },
  'unsigned': unsigned,
};

Map<String, Object?> _linkSync(String key, Map<String, Object?> content) => {
  'rooms': {
    'join': {
      teamRoomId: {
        'timeline': {
          'events': [
            {
              'type': Meeting.contentKey,
              'state_key': key,
              'content': content,
              'sender': '@other:example.org',
              'event_id': '\$link-$key',
              'origin_server_ts': 3,
            },
          ],
        },
      },
    },
  },
};

Future<ThreadAccount> _open(
  List<StrippedStateEvent> states, {
  List<Map<String, Object?>> stored = const [],
  ServerError eventLookup = ServerError.notFound,
}) async {
  SharedPreferences.setMockInitialValues({});
  final server = RecordingHomeserver()
    ..fail(const ServerRoute.get('rooms/'), eventLookup);
  final account = ThreadAccount(
    server,
    storedTeamRoomStates: states,
    storedTimeline: stored,
  );
  await account.start();
  return account;
}

Future<List<RoomMeeting>> _read(ThreadAccount account) =>
    RoomMeetingsDatasourceImpl(account).watchRoomMeetings(teamRoomId).first;

const _lookups = ServerRoute.get('rooms/$teamRoomId/event/');

const _leaveSync = <String, Object?>{
  'rooms': {
    'leave': {teamRoomId: <String, Object?>{}},
  },
};

Map<String, Object?> _redactionSyncOf({
  bool topLevel = true,
  bool inContent = true,
}) => {
  'rooms': {
    'join': {
      teamRoomId: {
        'timeline': {
          'events': [
            {
              'type': EventTypes.Redaction,
              if (topLevel) 'redacts': _pointedId,
              'content': {if (inContent) 'redacts': _pointedId},
              'sender': '@other:example.org',
              'event_id': r'$redaction',
              'origin_server_ts': 4,
            },
          ],
        },
      },
    },
  },
};

final _redactionSync = _redactionSyncOf();

final _manyIds = [for (var i = 0; i < 20; i++) '\$e$i'];

Future<ThreadAccount> _openLinked(
  RecordingHomeserver server, {
  List<String> eventIds = const [_pointedId],
  List<Map<String, Object?>>? stored,
}) async {
  SharedPreferences.setMockInitialValues({});
  final account = ThreadAccount(
    server,
    storedTeamRoomStates: [
      _encryption(),
      for (final id in eventIds) _link(id, {'event_id': id}),
    ],
    storedTimeline: stored,
  );
  await account.start();
  return account;
}

class _SlowRoom extends Room {
  _SlowRoom(Client client, this._load, {bool linked = true})
    : super(id: teamRoomId, client: client, membership: Membership.join) {
    if (linked) setState(_link('a', _card()));
  }

  final Future<void> Function() _load;
  var loads = 0;

  @override
  Future<void> postLoad() {
    loads++;
    return _load();
  }
}

Future<_SlowRoom> _slowRoom(
  Future<void> Function() load, {
  bool linked = true,
}) async {
  final account = await _open(const []);
  final room = _SlowRoom(account, load, linked: linked);
  account.rooms.add(room);
  return room;
}

class _RefusingHomeserver extends RecordingHomeserver {
  _RefusingHomeserver(this._status, this._error);

  final int _status;
  final Map<String, Object?> _error;
  var refusing = true;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final call = ServerCall(request);
    if (!refusing || !call.hits(_lookups)) return super.send(request);
    calls.add(call);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(_error))),
      _status,
      headers: {'content-type': 'application/json'},
    );
  }
}

const _brokenId = r'$broken';

class _Failures {
  final reported = <Object>[];
  final uncaught = <Object>[];
  final emissions = <List<RoomMeeting>>[];
  final events = <Object>[];
  late final StreamSubscription<List<RoomMeeting>> watch;

  void _emit(List<RoomMeeting> meetings) {
    emissions.add(meetings);
    events.add(meetings);
  }

  void _report(Object error) {
    reported.add(error);
    events.add(error);
  }
}

Future<_Failures> _watchFailures(Client client) async {
  final failures = _Failures();
  runZonedGuarded(() {
    failures.watch =
        RoomMeetingsDatasourceImpl(
              client,
              clock: _startClock,
              random: _Jitter(),
            )
            .watchRoomMeetings(teamRoomId)
            .listen(failures._emit, onError: failures._report);
    addTearDown(failures.watch.cancel);
  }, (error, _) => failures.uncaught.add(error));
  await pumpEventQueue();
  return failures;
}

class _UnreadableAccount extends ThreadAccount {
  _UnreadableAccount(super.server, {super.storedTeamRoomStates});

  Object? eventsUnreadableBy;

  @override
  DatabaseApi get database {
    final failure = eventsUnreadableBy;
    return failure == null ? super.database : _UnreadableEvents(failure);
  }
}

class _UnreadableEvents extends MockDatabase {
  _UnreadableEvents(this._failure);

  final Object _failure;

  @override
  Future<Event?> getEventById(String eventId, Room room) async =>
      throw _failure;
}

class _DisconnectedHomeserver extends RecordingHomeserver {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final call = ServerCall(request);
    if (!call.hits(_lookups)) return super.send(request);
    calls.add(call);
    throw http.ClientException('Connection refused', request.url);
  }
}

_RefusingHomeserver _rateLimited(int retryAfterMs) => _RefusingHomeserver(429, {
  'errcode': 'M_LIMIT_EXCEEDED',
  'error': 'Too many requests',
  'retry_after_ms': retryAfterMs,
});

final _start = DateTime.utc(2026, 12, 15);

class _GatedReads {
  final _gates = <Completer<void>>[];
  var emissions = 0;
  var _inFlight = 0;
  var mostInFlight = 0;
  late final _SlowRoom room;
  late final StreamSubscription<List<RoomMeeting>> subscription;

  ThreadAccount get account => room.client as ThreadAccount;

  Future<void> _load() async {
    _inFlight++;
    mostInFlight = max(mostInFlight, _inFlight);
    final gate = Completer<void>();
    _gates.add(gate);
    try {
      await gate.future;
    } finally {
      _inFlight--;
    }
  }

  Future<void> releaseAll() async {
    await pumpEventQueue();
    while (_gates.isNotEmpty) {
      _gates.removeAt(0).complete();
      await pumpEventQueue();
    }
  }

  Future<void> link(String key) async {
    room.setState(_link(key, _card()));
    await pumpEventQueue();
  }

  Future<void> redact() async {
    account.onTimelineEvent.add(
      Event.fromJson({
        'type': EventTypes.Redaction,
        'redacts': _pointedId,
        'content': const {'redacts': _pointedId},
        'sender': '@other:example.org',
        'event_id': r'$redaction',
        'origin_server_ts': 4,
        'room_id': teamRoomId,
      }, room),
    );
    await pumpEventQueue();
  }

  static Future<_GatedReads> idle() async {
    final reads = _GatedReads();
    reads.room = await _slowRoom(reads._load);
    reads.subscription = RoomMeetingsDatasourceImpl(
      reads.room.client,
    ).watchRoomMeetings(teamRoomId).listen((_) => reads.emissions++);
    addTearDown(reads.subscription.cancel);
    await reads.releaseAll();
    return reads;
  }
}

const _firstBackoff = Duration(milliseconds: 22500);

const _instant = Duration(microseconds: 1);

DateTime _startClock() => _start;

class _Jitter implements Random {
  _Jitter([this._values = const [0.5]]);

  final List<double> _values;
  var _next = 0;

  @override
  double nextDouble() => _values[_next++ % _values.length];

  @override
  int nextInt(int max) => throw UnimplementedError();

  @override
  bool nextBool() => throw UnimplementedError();
}

class _Watch {
  _Watch(
    this.account, {
    required DateTime Function() clock,
    required Random random,
  }) {
    _subscription = RoomMeetingsDatasourceImpl(
      account,
      clock: clock,
      random: random,
    ).watchRoomMeetings(teamRoomId).listen(_emit);
  }

  final ThreadAccount account;
  final emissions = <List<RoomMeeting>>[];
  final _emitted = StreamController<List<RoomMeeting>>.broadcast(sync: true);
  late final StreamSubscription<List<RoomMeeting>> _subscription;

  Meeting? get shown => emissions.last.single.meeting;

  void _emit(List<RoomMeeting> meetings) {
    emissions.add(meetings);
    _emitted.add(meetings);
  }

  Future<List<RoomMeeting>> next([
    bool Function(List<RoomMeeting>) test = _any,
  ]) => _emitted.stream.firstWhere(test);

  static bool _any(List<RoomMeeting> _) => true;

  Future<List<RoomMeeting>> readAgain() {
    final read = next();
    account.getRoomById(teamRoomId)!.onSessionKeyReceived.add('session');
    return read;
  }

  Future<void> receiveKeys([int count = 1]) async {
    for (var i = 0; i < count; i++) {
      account.getRoomById(teamRoomId)!.onSessionKeyReceived.add('session$i');
      await pumpEventQueue();
    }
  }

  Future<void> close() => _subscription.cancel();
}

Future<_Watch> _watch(
  RecordingHomeserver server, {
  DateTime Function() clock = _startClock,
  Random? random,
  List<String> eventIds = const [_pointedId],
}) async {
  final watch = _Watch(
    await _openLinked(server, eventIds: eventIds),
    clock: clock,
    random: random ?? _Jitter(),
  );
  await pumpEventQueue();
  addTearDown(watch.close);
  return watch;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('once the watch is cancelled', () {
    test('looks no more cards up', () async {
      final server = RecordingHomeserver()..hold(_lookups);
      final account = await _openLinked(server, eventIds: _manyIds);
      final watch = RoomMeetingsDatasourceImpl(
        account,
      ).watchRoomMeetings(teamRoomId).listen((_) {});
      await pumpEventQueue();

      await watch.cancel();
      server
        ..fail(_lookups, ServerError.notFound)
        ..release(_lookups);
      await pumpEventQueue();

      expect(server.callsTo(_lookups), hasLength(10));
    });

    test('reads nothing when the room finishes loading', () async {
      final loading = Completer<void>();
      final room = await _slowRoom(() => loading.future);
      final watch = RoomMeetingsDatasourceImpl(
        room.client,
      ).watchRoomMeetings(teamRoomId).listen((_) {});
      await pumpEventQueue();

      await watch.cancel();
      loading.complete();
      await pumpEventQueue();

      expect(room.loads, 1);
    });
  });

  test('fetches a card once while the room is watched', () async {
    const lookups = ServerRoute.get('rooms/$teamRoomId/event/');
    final server = RecordingHomeserver()..answer(lookups, _message());
    final account = ThreadAccount(
      server,
      storedTeamRoomStates: [
        _encryption(),
        _link('a', const {'event_id': _pointedId}),
      ],
    );
    await account.start();
    final emissions = RoomMeetingsDatasourceImpl(
      account,
    ).watchRoomMeetings(teamRoomId).take(2).toList();
    await pumpEventQueue();

    await account.receiveSync(_linkSync('b', const {'event_id': _pointedId}));

    expect((await emissions).last, hasLength(2));
    expect(server.callsTo(lookups), hasLength(1));
  });

  test('looks a card linked twice up once and shows it twice', () async {
    final server = RecordingHomeserver()..answer(_lookups, _message());
    SharedPreferences.setMockInitialValues({});
    final account = ThreadAccount(
      server,
      storedTeamRoomStates: [
        _encryption(),
        _link('a', const {'event_id': _pointedId}),
        _link('b', const {'event_id': _pointedId}),
      ],
    );
    await account.start();

    final result = await _read(account);

    expect(server.callsTo(_lookups), hasLength(1));
    expect(result.map((item) => item.meeting?.title), [
      'Roadmap review',
      'Roadmap review',
    ]);
  });

  group('in a room that is not encrypted', () {
    test('reads the meeting held by the state event', () async {
      final result = await _read(await _open([_link('a', _card())]));

      expect(result.single.id, 'a');
      expect(result.single.meeting?.title, 'Roadmap review');
    });

    test('ignores the state event of a removed meeting', () async {
      expect(await _read(await _open([_link('a', const {})])), isEmpty);
    });

    test('has no details for content that is not a meeting', () async {
      final result = await _read(
        await _open([
          _link('a', {'title': 42}),
        ]),
      );

      expect(result.single.meeting, isNull);
    });

    test('reads every meeting of the room', () async {
      final result = await _read(
        await _open([_link('a', _card('One')), _link('b', _card('Two'))]),
      );

      expect(result.map((item) => item.meeting?.title).toSet(), {'One', 'Two'});
    });
  });

  group('in an encrypted room', () {
    Future<List<RoomMeeting>> readPointing({
      required List<Map<String, Object?>> stored,
      Map<String, Object?> pointer = const {'event_id': _pointedId},
    }) async => _read(
      await _open([_encryption(), _link('a', pointer)], stored: stored),
    );

    test('reads the meeting card of the event it points to', () async {
      final result = await readPointing(stored: [_message()]);

      expect(result.single.meeting?.title, 'Roadmap review');
    });

    test('reads the card as first sent, not the edit', () async {
      final edit = _message(
        id: r'$edit',
        content: {
          'msgtype': 'm.text',
          'body': '* Moved',
          'm.relates_to': {'rel_type': 'm.replace', 'event_id': _pointedId},
          'm.new_content': {
            'msgtype': 'm.text',
            'body': 'Moved',
            Meeting.contentKey: _card('Moved'),
          },
        },
      );

      final result = await readPointing(stored: [_message(), edit]);

      expect(result.single.meeting?.title, 'Roadmap review');
    });

    test('has no details when the event is an edit', () async {
      final edit = _message(
        content: {
          'msgtype': 'm.text',
          'body': '* Moved',
          'm.relates_to': {'rel_type': 'm.replace', 'event_id': r'$other'},
          Meeting.contentKey: _card('Moved'),
        },
      );

      expect((await readPointing(stored: [edit])).single.meeting, isNull);
    });

    test('has no details when the event is missing', () async {
      expect((await readPointing(stored: const [])).single.meeting, isNull);
    });

    test('has no details when the homeserver cannot be reached', () async {
      final account = await _open([
        _encryption(),
        _link('a', const {'event_id': _pointedId}),
      ], eventLookup: ServerError.down);

      expect((await _read(account)).single.meeting, isNull);
    });

    test('has no details when the event was redacted', () async {
      final redacted = _message(
        content: const {},
        unsigned: {
          'redacted_because': {
            'type': 'm.room.redaction',
            'event_id': r'$redaction',
            'sender': '@other:example.org',
            'origin_server_ts': 3,
            'redacts': _pointedId,
            'content': <String, Object?>{},
          },
        },
      );

      expect((await readPointing(stored: [redacted])).single.meeting, isNull);
    });

    test('has no details when the event cannot be decrypted', () async {
      final encrypted = _message(
        type: EventTypes.Encrypted,
        content: {'algorithm': 'm.megolm.v1.aes-sha2', 'ciphertext': 'x'},
      );

      expect((await readPointing(stored: [encrypted])).single.meeting, isNull);
    });

    test('has no details without the id of an event', () async {
      final result = await readPointing(
        stored: [_message()],
        pointer: {'event_id': 42},
      );

      expect(result.single.meeting, isNull);
    });

    test('does not trust a meeting written in the state event', () async {
      final result = await readPointing(stored: const [], pointer: _card());

      expect(result.single.meeting, isNull);
    });

    test('has no details when the event holds no meeting', () async {
      final plain = _message(content: {'msgtype': 'm.text', 'body': 'hello'});

      expect((await readPointing(stored: [plain])).single.meeting, isNull);
    });
  });

  test('gives no meeting once the user left the room', () async {
    final account = await _open([_link('a', _card())]);
    account.getRoomById(teamRoomId)!.membership = Membership.leave;

    expect(await _read(account), isEmpty);
  });

  test(
    'gives no meeting when the user leaves while a card is looked up',
    () async {
      final server = RecordingHomeserver()
        ..answer(_lookups, _message())
        ..hold(_lookups);
      final account = await _openLinked(server);
      final first = RoomMeetingsDatasourceImpl(
        account,
      ).watchRoomMeetings(teamRoomId).first;
      await pumpEventQueue();

      account.getRoomById(teamRoomId)!.membership = Membership.leave;
      server.release(_lookups);

      expect(await first, isEmpty);
    },
  );

  test('looks the pointed event up in the room itself', () async {
    final server = RecordingHomeserver()
      ..fail(const ServerRoute.get('rooms/'), ServerError.notFound);
    final account = ThreadAccount(
      server,
      storedTeamRoomStates: [
        _encryption(),
        _link('a', const {'event_id': _pointedId}),
      ],
    );
    await account.start();

    await _read(account);

    expect(
      server.callsTo(const ServerRoute.get('rooms/$teamRoomId/event/')),
      hasLength(1),
    );
  });

  test('looks up a few pointed events at a time in a large room', () async {
    final server = RecordingHomeserver();
    const lookups = ServerRoute.get('rooms/');
    server.hold(lookups);
    final account = ThreadAccount(
      server,
      storedTeamRoomStates: [
        _encryption(),
        for (var i = 0; i < 200; i++) _link('m$i', {'event_id': '\$e$i'}),
      ],
    );
    await account.start();
    final read = _read(account);
    await pumpEventQueue();

    expect(server.callsTo(lookups).length, lessThanOrEqualTo(10));

    server
      ..fail(lookups, ServerError.notFound)
      ..release(lookups);
    expect(await read, hasLength(200));
  });

  test('gives no meeting for a room the account has not joined', () async {
    final account = await _open(const []);

    expect(
      await RoomMeetingsDatasourceImpl(account).watchRoomMeetings('!x:y').first,
      isEmpty,
    );
  });

  test('reads again when a meeting is linked', () async {
    final account = await _open([_link('a', _card('One'))]);
    final emissions = RoomMeetingsDatasourceImpl(
      account,
    ).watchRoomMeetings(teamRoomId).take(2).toList();
    await pumpEventQueue();

    await account.receiveSync(_linkSync('b', _card('Two')));

    final result = await emissions;
    expect(result.first.map((item) => item.id), ['a']);
    expect(result.last.map((item) => item.id).toSet(), {'a', 'b'});
  });

  test('drops the details of a card redacted while watching', () async {
    const lookups = ServerRoute.get('rooms/$teamRoomId/event/');
    final server = RecordingHomeserver()..answer(lookups, _message());
    final account = ThreadAccount(
      server,
      storedTeamRoomStates: [
        _encryption(),
        _link('a', const {'event_id': _pointedId}),
      ],
    );
    await account.start();
    final emissions = RoomMeetingsDatasourceImpl(
      account,
    ).watchRoomMeetings(teamRoomId).take(2).toList();
    await pumpEventQueue();

    await account.receiveSync(_redactionSync);

    final result = await emissions;
    expect(result.first.single.meeting, isNotNull);
    expect(result.last.single.meeting, isNull);
  });

  group('drops the details of a card redacted with its target only', () {
    for (final (name, topLevel) in [
      ('at the top level', true),
      ('in its content', false),
    ]) {
      test(name, () async {
        final server = RecordingHomeserver()..answer(_lookups, _message());
        final account = await _openLinked(server);
        final emissions = RoomMeetingsDatasourceImpl(
          account,
        ).watchRoomMeetings(teamRoomId).take(2).toList();
        await pumpEventQueue();

        await account.receiveSync(
          _redactionSyncOf(topLevel: topLevel, inContent: !topLevel),
        );

        expect((await emissions).last.single.meeting, isNull);
      });
    }
  });

  test('keeps the card on a redaction without a target', () async {
    final server = RecordingHomeserver()..answer(_lookups, _message());
    final account = await _openLinked(server);
    final emissions = RoomMeetingsDatasourceImpl(
      account,
    ).watchRoomMeetings(teamRoomId).take(2).toList();
    await pumpEventQueue();

    await account.receiveSync(
      _redactionSyncOf(topLevel: false, inContent: false),
    );
    await account.receiveSync(_linkSync('b', {'event_id': _pointedId}));

    final shown = (await emissions).last.firstWhere(
      (item) => item.id == _pointedId,
    );
    expect(shown.meeting?.title, 'Roadmap review');
  });

  test(
    'keeps the card of a room that is not encrypted when its message is redacted',
    () async {
      final account = await _open([
        _link('a', {..._card(), 'event_id': _pointedId}),
      ]);
      final emissions = RoomMeetingsDatasourceImpl(
        account,
      ).watchRoomMeetings(teamRoomId).take(2).toList();
      await pumpEventQueue();

      await account.receiveSync(_redactionSync);
      await account.receiveSync(_linkSync('b', _card('Two')));

      final shown = (await emissions).last.firstWhere((item) => item.id == 'a');
      expect(shown.meeting?.title, 'Roadmap review');
    },
  );

  test('never shows a card redacted while it is looked up', () async {
    final server = RecordingHomeserver()
      ..answer(_lookups, _message())
      ..hold(_lookups);
    final account = await _openLinked(server);
    final emissions = RoomMeetingsDatasourceImpl(
      account,
    ).watchRoomMeetings(teamRoomId).take(2).toList();
    await pumpEventQueue();

    await account.receiveSync(_redactionSync);
    server.release(_lookups);

    final result = await emissions;
    expect(result.map((list) => list.single.meeting), everyElement(isNull));
  });

  test('never shows a card redacted while another card is looked up', () async {
    const otherId = r'$other';
    const otherLookup = ServerRoute.get('rooms/$teamRoomId/event/$otherId');
    final server = RecordingHomeserver()
      ..answer(
        const ServerRoute.get('rooms/$teamRoomId/event/$_pointedId'),
        _message(),
      )
      ..answer(otherLookup, _message(id: otherId))
      ..hold(otherLookup);
    final account = await _openLinked(server, eventIds: [_pointedId, otherId]);
    final emissions = RoomMeetingsDatasourceImpl(
      account,
    ).watchRoomMeetings(teamRoomId).take(2).toList();
    await pumpEventQueue();

    await account.receiveSync(_redactionSync);
    server.release(otherLookup);

    final result = await emissions;
    expect(
      result.map((list) => list.firstWhere((item) => item.id == _pointedId)),
      everyElement(predicate<RoomMeeting>((item) => item.meeting == null)),
    );
  });

  group('asks the server once while room keys arrive, for', () {
    final servers = <String, RecordingHomeserver Function()>{
      'a missing event': () =>
          RecordingHomeserver()..fail(_lookups, ServerError.notFound),
      'a server that is down': () =>
          RecordingHomeserver()..fail(_lookups, ServerError.down),
      'a rate limited server': () => _rateLimited(1000),
      'a lookup that times out': () =>
          RecordingHomeserver()..loseResponses(_lookups),
      'a connection that fails': _DisconnectedHomeserver.new,
      'a session logged out by the server': () => _RefusingHomeserver(401, {
        'errcode': 'M_UNKNOWN_TOKEN',
        'error': 'Soft logged out',
        'soft_logout': true,
      }),
      'an event without a card': () => RecordingHomeserver()
        ..answer(
          _lookups,
          _message(content: {'msgtype': 'm.text', 'body': 'hello'}),
        ),
      'an event it cannot decrypt': () => RecordingHomeserver()
        ..answer(
          _lookups,
          _message(
            type: EventTypes.Encrypted,
            content: {'algorithm': 'm.megolm.v1.aes-sha2', 'ciphertext': 'x'},
          ),
        ),
    };
    for (final MapEntry(key: name, value: server) in servers.entries) {
      test(name, () async {
        final homeserver = server();
        final watch = await _watch(homeserver);

        await watch.receiveKeys(5);

        expect(homeserver.callsTo(_lookups), hasLength(1));
        expect(watch.shown, isNull);
      });
    }
  });

  test('shows the card once the server is back', () async {
    var now = DateTime.utc(2026, 12, 15);
    final server = RecordingHomeserver()..fail(_lookups, ServerError.down);
    final watch = await _watch(server, clock: () => now);

    server
      ..recover(_lookups)
      ..answer(_lookups, _message());
    now = now.add(const Duration(minutes: 1));
    await watch.receiveKeys();

    expect(watch.shown?.title, 'Roadmap review');
  });

  test(
    'waits the backoff its provider gives with the clock and jitter',
    () async {
      var now = _start;
      final server = RecordingHomeserver()..fail(_lookups, ServerError.down);
      final account = await _openLinked(server);
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          activeMatrixClientProvider.overrideWithValue(account),
          roomMeetingsClockProvider.overrideWithValue(() => now),
          roomMeetingsRandomProvider.overrideWithValue(_Jitter([0])),
        ],
      );
      final watch = container
          .read(roomMeetingsDatasourceProvider)
          .watchRoomMeetings(teamRoomId)
          .listen((_) {});
      addTearDown(watch.cancel);
      await pumpEventQueue();

      server
        ..recover(_lookups)
        ..answer(_lookups, _message());
      now = _start.add(const Duration(seconds: 15));
      account.getRoomById(teamRoomId)!.onSessionKeyReceived.add('session');
      await pumpEventQueue();

      expect(server.callsTo(_lookups), hasLength(2));
    },
  );

  group('asks again once without a room event when the wait is over', () {
    final cases = <String, (RecordingHomeserver Function(), Duration)>{
      'of a failed lookup': (
        () => RecordingHomeserver()..fail(_lookups, ServerError.down),
        _firstBackoff,
      ),
      'of a rate limit': (
        () => _rateLimited(const Duration(minutes: 5).inMilliseconds),
        const Duration(minutes: 5),
      ),
    };
    for (final MapEntry(key: name, value: (serverOf, wait)) in cases.entries) {
      test(name, () async {
        var now = _start;
        final server = serverOf();
        final watch = await _watch(server, clock: () => now);
        if (server is _RefusingHomeserver) server.refusing = false;
        server
          ..recover(_lookups)
          ..answer(_lookups, _message());
        now = _start.add(wait - _instant);
        await watch.readAgain();
        expect(server.callsTo(_lookups), hasLength(1));

        now = _start.add(wait);
        final shown = await watch.next((list) => list.single.meeting != null);

        expect(shown.single.meeting?.title, 'Roadmap review');
        final reads = watch.emissions.length;
        await pumpEventQueue();
        expect(watch.emissions, hasLength(reads));
      });
    }
  });

  group('once cancelled while it waits to ask again', () {
    late DateTime now;
    late _SlowRoom room;
    late _Watch watch;
    Completer<void>? loading;

    setUp(() async {
      now = _start;
      loading = null;
      room =
          await _slowRoom(
              () => loading?.future ?? Future.value(),
              linked: false,
            )
            ..setState(_encryption())
            ..setState(_link(_pointedId, const {'event_id': _pointedId}));
      watch = _Watch(
        room.client as ThreadAccount,
        clock: () => now,
        random: _Jitter(),
      );
      await watch.next();
      now = _start.add(_firstBackoff - _instant);
    });

    test('reads the room no more', () async {
      await watch.readAgain();
      final loads = room.loads;

      await watch.close();
      await pumpEventQueue();

      expect(room.loads, loads);
    });

    test('reads the room no more after the read it was doing', () async {
      final load = loading = Completer<void>();
      room.onSessionKeyReceived.add('session');
      await pumpEventQueue();
      await watch.close();
      final loads = room.loads;

      load.complete();
      await pumpEventQueue();

      expect(room.loads, loads);
    });
  });

  test(
    'asks again a failed lookup whose wait ended during a slow read',
    () async {
      const brokenRoute = ServerRoute.get('rooms/$teamRoomId/event/$_brokenId');
      const pointedRoute = ServerRoute.get(
        'rooms/$teamRoomId/event/$_pointedId',
      );
      var now = _start;
      final server = RecordingHomeserver()
        ..fail(brokenRoute, ServerError.notFound)
        ..answer(pointedRoute, _message())
        ..hold(pointedRoute);
      await _watch(server, clock: () => now, eventIds: [_pointedId, _brokenId]);
      server.recover(brokenRoute);
      now = _start.add(const Duration(seconds: 31));

      server.release(pointedRoute);
      await pumpEventQueue();

      expect(server.callsTo(brokenRoute), hasLength(2));
    },
  );

  test('gives up after 35 seconds a lookup the server never answers', () {
    fakeAsync((async) {
      final server = RecordingHomeserver()..hold(_lookups);
      _Watch? watch;
      _openLinked(server).then(
        (account) => watch = _Watch(
          account,
          clock: () => _start.add(async.elapsed),
          random: _Jitter(),
        ),
      );

      async.elapse(const Duration(seconds: 34));
      expect(server.callsTo(_lookups), hasLength(1));
      expect(watch?.emissions, isEmpty);

      async.elapse(const Duration(seconds: 1));
      expect(watch?.emissions.single.single.meeting, isNull);

      watch?.close();
      async.flushMicrotasks();
    });
  });

  test('waits the delay in the body of a rate limit', () async {
    var now = _start;
    final server = _rateLimited(const Duration(minutes: 5).inMilliseconds)
      ..answer(_lookups, _message());
    final watch = await _watch(server, clock: () => now);

    now = now.add(const Duration(minutes: 4));
    await watch.receiveKeys();
    expect(server.callsTo(_lookups), hasLength(1));

    server.refusing = false;
    now = now.add(const Duration(minutes: 2));
    await watch.receiveKeys();
    expect(watch.shown?.title, 'Roadmap review');
  });

  test('asks for no other card while the server is rate limited', () async {
    final server = _rateLimited(const Duration(minutes: 5).inMilliseconds);

    await _watch(server, eventIds: [for (var i = 0; i < 30; i++) '\$e$i']);

    expect(server.callsTo(_lookups), hasLength(10));
  });

  test('waits its own backoff when a rate limit asks for less', () async {
    var now = _start;
    final server = _rateLimited(const Duration(seconds: 1).inMilliseconds);
    final watch = await _watch(server, clock: () => now);

    now = now.add(const Duration(seconds: 10));
    await watch.receiveKeys();

    expect(server.callsTo(_lookups), hasLength(1));
  });

  test('keeps the longest wait of rate limits that come together', () async {
    var now = _start;
    final server = _rateLimited(const Duration(seconds: 1).inMilliseconds);
    final watch = await _watch(
      server,
      clock: () => now,
      random: _Jitter([0.9, 0]),
      eventIds: [_pointedId, r'$other'],
    );

    now = now.add(const Duration(seconds: 20));
    await watch.receiveKeys();

    expect(server.callsTo(_lookups), hasLength(2));
  });

  test(
    'holds every lookup for the backoff of a rate limit without a delay',
    () async {
      var now = _start;
      final server = _RefusingHomeserver(429, {
        'errcode': 'M_LIMIT_EXCEEDED',
        'error': 'Too many requests',
      });
      final watch = await _watch(
        server,
        clock: () => now,
        random: _Jitter([0.9, 0]),
        eventIds: [_pointedId, r'$other'],
      );

      now = _start.add(const Duration(seconds: 20));
      await watch.receiveKeys();
      expect(server.callsTo(_lookups), hasLength(2));

      now = _start.add(const Duration(seconds: 29));
      await watch.receiveKeys();
      expect(server.callsTo(_lookups), hasLength(4));
    },
  );

  test('waits only its backoff on a server error that gives a delay', () async {
    var now = _start;
    final server = _RefusingHomeserver(500, {
      'errcode': 'M_UNKNOWN',
      'error': 'Server down',
      'retry_after_ms': const Duration(minutes: 5).inMilliseconds,
    });
    final watch = await _watch(
      server,
      clock: () => now,
      random: _Jitter([0, 0.9]),
      eventIds: [_pointedId, r'$other'],
    );

    now = now.add(const Duration(seconds: 20));
    await watch.receiveKeys();

    expect(server.callsTo(_lookups), hasLength(3));
  });

  test('has no details when the device cannot read a held card', () async {
    SharedPreferences.setMockInitialValues({});
    final account = _UnreadableAccount(
      _rateLimited(const Duration(minutes: 5).inMilliseconds),
      storedTeamRoomStates: [
        _encryption(),
        _link(_pointedId, {'event_id': _pointedId}),
      ],
    );
    await account.start();
    final watch = _Watch(account, clock: _startClock, random: _Jitter());
    addTearDown(watch.close);
    await pumpEventQueue();

    account.eventsUnreadableBy = Exception('The device storage is unreadable');
    await watch.receiveKeys();

    expect(watch.emissions, hasLength(2));
    expect(watch.shown, isNull);
  });

  test(
    'keeps showing the stored cards while the server is rate limited',
    () async {
      final storedId = _manyIds.last;
      final watch = _Watch(
        await _openLinked(
          _rateLimited(const Duration(minutes: 5).inMilliseconds),
          eventIds: _manyIds,
          stored: [_message(id: storedId)],
        ),
        clock: _startClock,
        random: _Jitter(),
      );
      addTearDown(watch.close);
      await pumpEventQueue();

      final stored = watch.emissions.last.singleWhere(
        (item) => item.id == storedId,
      );
      expect(stored.meeting?.title, 'Roadmap review');
    },
  );

  test('stops asking for a missing event after five lookups', () async {
    var now = _start;
    final server = RecordingHomeserver()..fail(_lookups, ServerError.notFound);
    final watch = await _watch(server, clock: () => now);

    for (var i = 0; i < 10; i++) {
      now = now.add(const Duration(days: 1));
      await watch.receiveKeys();
    }

    expect(server.callsTo(_lookups), hasLength(5));
  });

  test('waits twice as long after each failed lookup', () async {
    var now = _start;
    final server = RecordingHomeserver()..fail(_lookups, ServerError.down);
    final watch = await _watch(server, clock: () => now);
    Future<int> lookupsAt(Duration elapsed) async {
      now = _start.add(elapsed);
      await watch.receiveKeys();
      return server.callsTo(_lookups).length;
    }

    expect(await lookupsAt(const Duration(seconds: 22)), 1);
    expect(await lookupsAt(const Duration(seconds: 23)), 2);
    expect(await lookupsAt(const Duration(seconds: 67)), 2);
    expect(await lookupsAt(const Duration(seconds: 68)), 3);
  });

  test(
    'asks again at different times for cards that failed together',
    () async {
      var now = _start;
      final server = RecordingHomeserver()..fail(_lookups, ServerError.down);
      final watch = await _watch(
        server,
        clock: () => now,
        random: _Jitter([0, 0.9]),
        eventIds: [_pointedId, r'$other'],
      );

      now = now.add(const Duration(seconds: 20));
      await watch.receiveKeys();

      expect(server.callsTo(_lookups), hasLength(3));
    },
  );

  group('while a card is looked up', () {
    late RecordingHomeserver server;
    late ThreadAccount account;
    late Future<List<List<RoomMeeting>>> emissions;

    setUp(() async {
      server = RecordingHomeserver()
        ..answer(_lookups, _message())
        ..hold(_lookups);
      account = await _openLinked(server);
      emissions = RoomMeetingsDatasourceImpl(
        account,
      ).watchRoomMeetings(teamRoomId).take(2).toList();
      await pumpEventQueue();
    });

    test('reads again when a meeting is linked', () async {
      await account.receiveSync(_linkSync('b', _card('Two')));
      server.release(_lookups);

      expect((await emissions).last, hasLength(2));
    });

    test('reads again when a room key arrives', () async {
      account.getRoomById(teamRoomId)!.onSessionKeyReceived.add('session');
      server.release(_lookups);

      expect(await emissions, hasLength(2));
    });

    test('shows no card once the user is removed from the room', () async {
      await account.receiveSync(_leaveSync);
      server.release(_lookups);

      expect(await emissions, everyElement(isEmpty));
    });
  });

  test('gives no meeting without an account', () async {
    expect(
      await const RoomMeetingsDatasourceImpl(
        null,
      ).watchRoomMeetings(teamRoomId).toList(),
      isEmpty,
    );
  });

  test('reads the meetings of a room that fails to load', () async {
    final room = await _slowRoom(() async => throw Exception('unreadable'));

    final result = await RoomMeetingsDatasourceImpl(
      room.client,
    ).watchRoomMeetings(teamRoomId).first;

    expect(result.single.meeting?.title, 'Roadmap review');
  });

  test('reports a room whose meetings cannot load instead of none', () async {
    final room = await _slowRoom(
      () async => throw Exception('unreadable'),
      linked: false,
    );

    final failures = await _watchFailures(room.client);

    expect(failures.emissions, isEmpty);
    expect(failures.reported.single, isA<RoomMeetingsReadException>());
  });

  test(
    'reports once a logout during the lookups and keeps every card',
    () async {
      final server = RecordingHomeserver()..hold(_lookups);
      final account = await _openLinked(server, eventIds: _manyIds);
      final failures = await _watchFailures(account);
      final logsBefore = Logs().outputEvents.length;

      account.accessToken = null;
      server
        ..fail(_lookups, ServerError.notFound)
        ..release(_lookups);
      await pumpEventQueue();

      expect(server.callsTo(_lookups), hasLength(10));
      expect(failures.reported.single, isA<RoomMeetingsLoggedOutException>());
      expect(failures.emissions.single, hasLength(_manyIds.length));
      expect(failures.uncaught, isEmpty);
      expect(
        Logs().outputEvents.skip(logsBefore).map((log) => log.level),
        isNot(contains(Level.error)),
      );
    },
  );

  test(
    'shows a stored card after a logout while the lookups are held',
    () async {
      final storedId = _manyIds.last;
      final account = await _openLinked(
        _rateLimited(const Duration(minutes: 5).inMilliseconds),
        eventIds: _manyIds,
        stored: const [],
      );
      final failures = await _watchFailures(account);
      await account.receiveSync({
        'rooms': {
          'join': {
            teamRoomId: {
              'timeline': {
                'events': [_message(id: storedId)],
              },
            },
          },
        },
      });

      account.accessToken = null;
      account.getRoomById(teamRoomId)!.onSessionKeyReceived.add('session');
      await pumpEventQueue();

      final stored = failures.emissions.last.singleWhere(
        (item) => item.id == storedId,
      );
      expect(stored.meeting?.title, 'Roadmap review');
      expect(failures.reported, isEmpty);
    },
  );

  group('shows the other cards when the server sends an event', () {
    Map<String, Object?> broken(String field, Object? value) =>
        {..._message(id: _brokenId), field: value}
          ..removeWhere((_, value) => value == null);
    final malformed = <String, Map<String, Object?>>{
      'without a type': broken('type', null),
      'with content that is not an object': broken('content', 'text'),
      'without an id': broken('event_id', null),
      'with a sender that is not text': broken('sender', 42),
      'without a time': broken('origin_server_ts', null),
      'with a room id that is not text': broken('room_id', 42),
      'with a redacted id that is not text': broken('redacts', 42),
      'with unsigned data that is not an object': broken('unsigned', 'text'),
      'with a redaction without a type': broken('unsigned', {
        'redacted_because': {'sender': '@other:example.org', 'content': {}},
      }),
    };
    for (final MapEntry(key: name, value: event) in malformed.entries) {
      test(name, () async {
        final server = RecordingHomeserver()
          ..answer(
            const ServerRoute.get('rooms/$teamRoomId/event/$_brokenId'),
            event,
          )
          ..answer(_lookups, _message());
        final account = await _openLinked(
          server,
          eventIds: [_pointedId, _brokenId],
        );

        final failures = await _watchFailures(account);

        expect(failures.uncaught, isEmpty);
        expect(
          {
            for (final item in failures.emissions.single)
              item.id: item.meeting?.title,
          },
          {_pointedId: 'Roadmap review', _brokenId: null},
        );
      });
    }
  });

  group('while a read fails', () {
    test('reports the failure of each read once, after its list', () async {
      final server = RecordingHomeserver()..hold(_lookups);
      final account = await _openLinked(server, eventIds: _manyIds);
      final failures = await _watchFailures(account);

      account.getRoomById(teamRoomId)!.onSessionKeyReceived.add('session');
      account.accessToken = null;
      server
        ..fail(_lookups, ServerError.notFound)
        ..release(_lookups);
      await pumpEventQueue();

      expect(failures.events, [
        isA<List<RoomMeeting>>(),
        isA<RoomMeetingsLoggedOutException>(),
        isA<List<RoomMeeting>>(),
        isA<RoomMeetingsLoggedOutException>(),
      ]);
      expect(failures.uncaught, isEmpty);
    });

    test('sends nothing once the list is closed', () async {
      Completer<void>? loading;
      final room = await _slowRoom(() async {
        final load = loading;
        if (load == null) return;
        await load.future;
        throw Exception('unreadable');
      }, linked: false);
      final failures = await _watchFailures(room.client);
      final load = loading = Completer<void>();
      room.setState(_link('a', const {}));
      await pumpEventQueue();
      await failures.watch.cancel();
      final events = failures.events.length;

      load.complete();
      await pumpEventQueue();

      expect(room.loads, 3);
      expect(failures.events, hasLength(events));
      expect(failures.uncaught, isEmpty);
    });
  });

  test('lets an error thrown by a lookup surface unreported', () async {
    SharedPreferences.setMockInitialValues({});
    final account = _UnreadableAccount(
      RecordingHomeserver()..answer(_lookups, _message()),
      storedTeamRoomStates: [
        _encryption(),
        _link(_pointedId, {'event_id': _pointedId}),
      ],
    );
    await account.start();
    await account.getRoomById(teamRoomId)!.postLoad();
    account.eventsUnreadableBy = TypeError();

    final failures = await _watchFailures(account);

    expect(failures.uncaught.single, isA<TypeError>());
    expect(failures.reported, isEmpty);
  });

  test('empties the list when the user is removed from the room', () async {
    final account = await _open([_link('a', _card())]);
    final emissions = RoomMeetingsDatasourceImpl(
      account,
    ).watchRoomMeetings(teamRoomId).take(2).toList();
    await pumpEventQueue();

    await account.receiveSync(_leaveSync);

    final result = await emissions;
    expect(result.first, hasLength(1));
    expect(result.last, isEmpty);
  });

  group('reads one at a time and once more after any triggers', () {
    final steps = <String, Future<void> Function(_GatedReads)>{
      'idle': (_) async {},
      'reading': (reads) => reads.link('b'),
      'reading then again': (reads) async {
        await reads.link('b');
        await reads.link('c');
      },
    };
    final triggers = <String, Future<void> Function(_GatedReads)>{
      'a meeting link': (reads) => reads.link('d'),
      'a room key': (reads) async {
        reads.room.onSessionKeyReceived.add('session');
        await pumpEventQueue();
      },
      'a redaction': (reads) => reads.redact(),
      'leaving the room': (reads) => reads.account.receiveSync(_leaveSync),
      'a cancel': (reads) => reads.subscription.cancel(),
    };
    final whileReading = {
      'a meeting link': (emissions: 2, loads: 2),
      'a room key': (emissions: 2, loads: 2),
      'a redaction': (emissions: 2, loads: 2),
      'leaving the room': (emissions: 2, loads: 1),
      'a cancel': (emissions: 0, loads: 1),
    };
    final expected = {
      'idle': {
        'a meeting link': (emissions: 1, loads: 1),
        'a room key': (emissions: 0, loads: 0),
        'a redaction': (emissions: 0, loads: 0),
        'leaving the room': (emissions: 1, loads: 0),
        'a cancel': (emissions: 0, loads: 0),
      },
      'reading': whileReading,
      'reading then again': whileReading,
    };
    for (final MapEntry(key: step, value: enter) in steps.entries) {
      for (final MapEntry(key: trigger, value: fire) in triggers.entries) {
        test('$step, then $trigger', () async {
          final reads = await _GatedReads.idle();
          final emissionsBefore = reads.emissions;
          final loadsBefore = reads.room.loads;

          await enter(reads);
          await fire(reads);
          await reads.releaseAll();

          expect((
            emissions: reads.emissions - emissionsBefore,
            loads: reads.room.loads - loadsBefore,
          ), expected[step]![trigger]);
          expect(reads.mostInFlight, 1);
        });
      }
    }
  });
}
