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

bool _rings(EventContext context, {String? relatesTo = r'$join'}) =>
    CallRingTracker.stillRings(
      context,
      ring: _ring(relatesTo: relatesTo),
      receiverId: _bob,
    );

final _caller = _member(_alice);
final _hungUp = _member(_alice, device: null, id: r'$leave');

void _callerTests() {
  group('CallRingTracker.stillRings, the _caller', () {
    test('the _caller is still in the call: rings', () {
      expect(_rings(_context(state: [_caller])), isTrue);
    });

    test('the _caller hung up an empty call: silent', () {
      expect(_rings(_context(state: [_hungUp])), isFalse);
    });

    test('the _caller left and called again: the new ring rings', () {
      final again = _member(_alice, id: r'$join2');

      expect(_rings(_context(state: [again]), relatesTo: r'$join2'), isTrue);
    });

    test('the _caller membership of the ring is not live: rings', () {
      expect(_rings(_context(state: [_member(_alice, device: null)])), isTrue);
    });

    test('a ring with no relation, the _caller left: rings', () {
      expect(_rings(_context(state: [_hungUp]), relatesTo: null), isTrue);
    });

    test('no call member in the state: rings', () {
      expect(_rings(_context()), isTrue);
    });

    test('only someone else left: rings', () {
      final left = _member(_carol, device: null, id: r'$carol');

      expect(_rings(_context(state: [left])), isTrue);
    });

    test('the _caller left and someone else left: silent', () {
      final left = _member(_carol, device: null, id: r'$carol');

      expect(_rings(_context(state: [_hungUp, left])), isFalse);
    });

    test('the _caller membership of the ring expired: rings', () {
      final expired = _expiredMember(_alice);

      expect(_rings(_context(state: [expired])), isTrue);
    });
  });
}

void _accountTests() {
  group('CallRingTracker.stillRings, the call members', () {
    test('answered on another device of the account: silent', () {
      final mine = _member(_bob, device: 'OTHER', id: r'$mine');

      expect(_rings(_context(state: [_caller, mine])), isFalse);
    });

    test('another device of the account left the call: rings', () {
      final expired = _expiredMember(_bob, device: 'OTHER', id: r'$mine');

      expect(_rings(_context(state: [_caller, expired])), isTrue);
    });

    test('someone else joined: rings', () {
      final other = _member(_carol, id: r'$carol');

      expect(_rings(_context(state: [_caller, other])), isTrue);
    });
  });
}

void _declineTests() {
  group('CallRingTracker.stillRings, the declines', () {
    test('declined on another device of the account: silent', () {
      final context = _context(state: [_caller], after: [_decline(_bob)]);

      expect(_rings(context), isFalse);
    });

    test('declined with the stable type: silent', () {
      final decline = _decline(_bob, type: _stableDeclineType);

      expect(_rings(_context(state: [_caller], after: [decline])), isFalse);
    });

    test('someone else declined: rings', () {
      final context = _context(state: [_caller], after: [_decline(_carol)]);

      expect(_rings(context), isTrue);
    });

    test('a decline of another ring: rings', () {
      final decline = _decline(_bob, ringId: r'$other');

      expect(_rings(_context(state: [_caller], after: [decline])), isTrue);
    });

    test('no state in the answer: rings', () {
      expect(_rings(_context(state: null)), isTrue);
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
  _callerTests();
  _accountTests();
  _declineTests();
  _serverTests();
}
