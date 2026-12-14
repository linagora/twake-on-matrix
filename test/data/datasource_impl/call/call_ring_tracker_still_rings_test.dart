import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource_impl/call/call_ring_tracker.dart';

const _roomId = '!room:hs.test';
const _memberType = 'org.matrix.msc3401.call.member';

final _now = DateTime.now();

enum _User {
  alice('@alice:hs.test'),
  bob('@bob:hs.test'),
  carol('@carol:hs.test');

  const _User(this.id);

  final String id;
}

enum _Device {
  main('DEV'),
  other('OTHER'),
  none(null);

  const _Device(this.id);

  final String? id;
}

enum _EventId {
  ring(r'$ring'),
  otherRing(r'$other'),
  join(r'$join'),
  leave(r'$leave'),
  mine(r'$mine'),
  carol(r'$carol'),
  decline(r'$decline');

  const _EventId(this.value);

  final String value;
}

enum _DeclineType {
  unstable('org.matrix.msc4310.rtc.decline'),
  stable('m.rtc.decline');

  const _DeclineType(this.value);

  final String value;
}

const _justJoined = Duration(seconds: 10);
const _longAgo = Duration(hours: 5);

MatrixEvent _member(
  _User sender, {
  _Device device = _Device.main,
  _EventId id = _EventId.join,
  Duration age = _justJoined,
}) => MatrixEvent(
  type: _memberType,
  eventId: id.value,
  senderId: sender.id,
  stateKey: '_${sender.id}_${device.id ?? ''}_m.call',
  originServerTs: _now.subtract(age),
  content: {
    if (device.id case final deviceId?) 'device_id': deviceId,
    'expires': const Duration(hours: 4).inMilliseconds,
    'created_ts': _now.subtract(age).millisecondsSinceEpoch,
  },
);

Map<String, Object> _reference(_EventId target) => {
  'm.relates_to': {'rel_type': 'm.reference', 'event_id': target.value},
};

MatrixEvent _decline(
  _User sender, {
  _DeclineType type = _DeclineType.unstable,
  _EventId ring = _EventId.ring,
}) => MatrixEvent(
  type: type.value,
  eventId: _EventId.decline.value,
  senderId: sender.id,
  originServerTs: _now,
  content: _reference(ring),
);

EventContext _context({
  List<MatrixEvent>? state = const [],
  List<MatrixEvent> after = const [],
}) => EventContext(state: state, eventsAfter: after);

Event _ring({Map<String, Object>? relation}) => Event.fromMatrixEvent(
  MatrixEvent(
    type: 'org.matrix.msc4075.rtc.notification',
    eventId: _EventId.ring.value,
    senderId: _User.alice.id,
    originServerTs: _now,
    content: {
      'notification_type': 'ring',
      ...relation ?? _reference(_EventId.join),
    },
  ),
  Room(id: _roomId, client: _FakeClient()),
);

class _FakeClient extends Fake implements Client {
  _FakeClient({this.context, this.failure});

  final EventContext? context;
  final Exception? failure;
  final requests = <({String roomId, String eventId, String? filter})>[];

  @override
  String? get userID => _User.bob.id;

  @override
  Future<EventContext> getEventContext(
    String roomId,
    String eventId, {
    int? limit,
    String? filter,
  }) async {
    requests.add((roomId: roomId, eventId: eventId, filter: filter));
    if (failure case final error?) throw error;
    if (context == null) return Completer<EventContext>().future;
    return context!;
  }
}

final _caller = _member(_User.alice);
final _hungUp = _member(_User.alice, device: _Device.none, id: _EventId.leave);
final _carolLeft = _member(
  _User.carol,
  device: _Device.none,
  id: _EventId.carol,
);
final _bobElsewhere = _member(
  _User.bob,
  device: _Device.other,
  id: _EventId.mine,
);

EventContext _withDecline(MatrixEvent decline) =>
    _context(state: [_caller], after: [decline]);

final _ringing = <String, EventContext>{
  'the caller is still in the call': _context(state: [_caller]),
  'the caller membership of the ring is not live': _context(
    state: [_member(_User.alice, device: _Device.none)],
  ),
  'no call member in the state': _context(),
  'only someone else left': _context(state: [_carolLeft]),
  'the caller membership of the ring expired': _context(
    state: [_member(_User.alice, age: _longAgo)],
  ),
  'another device of the account left the call': _context(
    state: [
      _caller,
      _member(
        _User.bob,
        device: _Device.other,
        id: _EventId.mine,
        age: _longAgo,
      ),
    ],
  ),
  'someone else joined': _context(
    state: [
      _caller,
      _member(_User.carol, id: _EventId.carol),
    ],
  ),
  'someone else declined': _withDecline(_decline(_User.carol)),
  'a decline of another ring': _withDecline(
    _decline(_User.bob, ring: _EventId.otherRing),
  ),
  'no state in the answer': _context(state: null),
};

final _silent = <String, EventContext>{
  'the caller hung up an empty call': _context(state: [_hungUp]),
  'the caller and someone else left': _context(state: [_hungUp, _carolLeft]),
  'answered on another device of the account': _context(
    state: [_caller, _bobElsewhere],
  ),
  'declined on another device of the account': _withDecline(
    _decline(_User.bob),
  ),
  'declined with the stable type': _withDecline(
    _decline(_User.bob, type: _DeclineType.stable),
  ),
};

bool _stillRings(EventContext context, {Event? ring}) =>
    CallRingTracker.stillRings(
      context,
      ring: ring ?? _ring(),
      receiverId: _User.bob.id,
    );

void _stillRingsTests() {
  group('CallRingTracker.stillRings', () {
    _ringing.forEach((name, context) {
      test('$name: rings', () => expect(_stillRings(context), isTrue));
    });
    _silent.forEach((name, context) {
      test('$name: silent', () => expect(_stillRings(context), isFalse));
    });
    test('a ring with no relation, the caller left: rings', () {
      final ring = _ring(relation: const {});

      expect(_stillRings(_context(state: [_hungUp]), ring: ring), isTrue);
    });
  });
}

void _serverTests() {
  group('CallRingTracker.stillRingsOnServer', () {
    test(
      'asks the context of the ring for its call members and declines',
      () async {
        final client = _FakeClient(context: _context());

        await CallRingTracker.stillRingsOnServer(client, _ring());

        expect(client.requests.single.roomId, _roomId);
        expect(client.requests.single.eventId, _EventId.ring.value);
        expect(jsonDecode(client.requests.single.filter!), {
          'types': [
            _memberType,
            ..._DeclineType.values.map((type) => type.value),
          ],
        });
      },
    );

    test('a call that ended: silent', () async {
      final client = _FakeClient(context: _context(state: [_hungUp]));

      expect(
        await CallRingTracker.stillRingsOnServer(client, _ring()),
        isFalse,
      );
    });

    test('a server that never answers rings after 2 s', () {
      fakeAsync((async) {
        bool? rings;
        CallRingTracker.stillRingsOnServer(
          _FakeClient(),
          _ring(),
        ).then((value) => rings = value);

        async.elapse(const Duration(milliseconds: 1999));
        expect(rings, isNull);
        async.elapse(const Duration(milliseconds: 2));
        expect(rings, isTrue);
      });
    });

    test('the same ring checked twice gives the same answer', () async {
      final client = _FakeClient(context: _context(state: [_caller]));

      final first = await CallRingTracker.stillRingsOnServer(client, _ring());
      final second = await CallRingTracker.stillRingsOnServer(client, _ring());

      expect([first, second], [true, true]);
    });

    test('a failed request rings: a late ring beats a missed call', () async {
      final client = _FakeClient(failure: Exception('offline'));

      expect(await CallRingTracker.stillRingsOnServer(client, _ring()), isTrue);
    });
  });
}

void main() {
  _stillRingsTests();
  _serverTests();
}
