import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource_impl/call/call_ring_tracker.dart';

const _roomId = '!room:hs.test';
const _ringId = r'$ring';
const _alice = '@alice:hs.test';
const _bob = '@bob:hs.test';
const _carol = '@carol:hs.test';
const _memberType = 'org.matrix.msc3401.call.member';
const _declineType = 'org.matrix.msc4310.rtc.decline';
const _stableDeclineType = 'm.rtc.decline';

final _now = DateTime.now();

MatrixEvent _membership(
  String sender, {
  required String? device,
  required String id,
  required Duration created,
}) => MatrixEvent(
  type: _memberType,
  eventId: id,
  senderId: sender,
  stateKey: '_${sender}_${device ?? ''}_m.call',
  originServerTs: _now.add(created),
  content: {
    if (device != null) 'device_id': device,
    'expires': const Duration(hours: 4).inMilliseconds,
    'created_ts': _now.add(created).millisecondsSinceEpoch,
  },
);

MatrixEvent _member(
  String sender, {
  String? device = 'DEV',
  String id = r'$join',
}) => _membership(
  sender,
  device: device,
  id: id,
  created: const Duration(seconds: -10),
);

MatrixEvent _expiredMember(
  String sender, {
  String? device = 'DEV',
  String id = r'$join',
}) => _membership(
  sender,
  device: device,
  id: id,
  created: const Duration(hours: -5),
);

MatrixEvent _decline(
  String sender, {
  String type = _declineType,
  String ringId = _ringId,
}) => MatrixEvent(
  type: type,
  eventId: r'$decline',
  senderId: sender,
  originServerTs: _now,
  content: {
    'm.relates_to': {'rel_type': 'm.reference', 'event_id': ringId},
  },
);

EventContext _context({
  List<MatrixEvent>? state = const [],
  List<MatrixEvent> after = const [],
}) => EventContext(state: state, eventsAfter: after);

Event _ring({String? relatesTo = r'$join'}) => Event.fromMatrixEvent(
  MatrixEvent(
    type: 'org.matrix.msc4075.rtc.notification',
    eventId: _ringId,
    senderId: _alice,
    originServerTs: _now,
    content: {
      'notification_type': 'ring',
      if (relatesTo != null)
        'm.relates_to': {'rel_type': 'm.reference', 'event_id': relatesTo},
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
  String? get userID => _bob;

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

class _Case {
  const _Case(
    this.name,
    this.context, {
    this.rings = true,
    this.relatesTo = r'$join',
  });

  final String name;
  final EventContext context;
  final bool rings;
  final String? relatesTo;
}

final _caller = _member(_alice);
final _hungUp = _member(_alice, device: null, id: r'$leave');
final _carolLeft = _member(_carol, device: null, id: r'$carol');
final _mine = _member(_bob, device: 'OTHER', id: r'$mine');

EventContext _withDecline(MatrixEvent decline) =>
    _context(state: [_caller], after: [decline]);

final _cases = <_Case>[
  _Case('the caller is still in the call', _context(state: [_caller])),
  _Case(
    'the caller hung up an empty call',
    _context(state: [_hungUp]),
    rings: false,
  ),
  _Case(
    'the caller left and called again',
    _context(state: [_member(_alice, id: r'$join2')]),
    relatesTo: r'$join2',
  ),
  _Case(
    'the caller membership of the ring is not live',
    _context(state: [_member(_alice, device: null)]),
  ),
  _Case(
    'a ring with no relation, the caller left',
    _context(state: [_hungUp]),
    relatesTo: null,
  ),
  _Case('no call member in the state', _context()),
  _Case('only someone else left', _context(state: [_carolLeft])),
  _Case(
    'the caller and someone else left',
    _context(state: [_hungUp, _carolLeft]),
    rings: false,
  ),
  _Case(
    'the caller membership of the ring expired',
    _context(state: [_expiredMember(_alice)]),
  ),
  _Case(
    'answered on another device of the account',
    _context(state: [_caller, _mine]),
    rings: false,
  ),
  _Case(
    'another device of the account left the call',
    _context(
      state: [
        _caller,
        _expiredMember(_bob, device: 'OTHER', id: r'$mine'),
      ],
    ),
  ),
  _Case(
    'someone else joined',
    _context(
      state: [
        _caller,
        _member(_carol, id: r'$carol'),
      ],
    ),
  ),
  _Case(
    'declined on another device of the account',
    _withDecline(_decline(_bob)),
    rings: false,
  ),
  _Case(
    'declined with the stable type',
    _withDecline(_decline(_bob, type: _stableDeclineType)),
    rings: false,
  ),
  _Case('someone else declined', _withDecline(_decline(_carol))),
  _Case(
    'a decline of another ring',
    _withDecline(_decline(_bob, ringId: r'$other')),
  ),
  _Case('no state in the answer', _context(state: null)),
];

void _stillRingsTests() {
  group('CallRingTracker.stillRings', () {
    for (final item in _cases) {
      test('${item.name}: ${item.rings ? 'rings' : 'silent'}', () {
        final ring = _ring(relatesTo: item.relatesTo);

        final result = CallRingTracker.stillRings(
          item.context,
          ring: ring,
          receiverId: _bob,
        );

        expect(result, item.rings);
      });
    }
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
        expect(client.requests.single.eventId, _ringId);
        expect(jsonDecode(client.requests.single.filter!), {
          'types': [_memberType, _declineType, _stableDeclineType],
        });
      },
    );

    test('a call that ended: silent', () async {
      final client = _FakeClient(
        context: _context(
          state: [_member(_alice, device: null, id: r'$leave')],
        ),
      );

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
      final client = _FakeClient(context: _context(state: [_member(_alice)]));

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
