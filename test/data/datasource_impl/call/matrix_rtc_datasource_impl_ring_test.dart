import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports, the SDK does not export the type of its streams.
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/datasource_impl/call/call_ring_tracker.dart';
import 'package:twake_chat/data/datasource_impl/call/matrix_rtc_datasource_impl.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_person.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';

const _room = CallRoom('!room:hs.test');
const _join = CallJoin(room: _room, serviceUrl: 'https://rtc.test');
const _videoJoin = CallJoin(
  room: _room,
  serviceUrl: 'https://rtc.test',
  isVideo: true,
);

const _ringType = 'org.matrix.msc4075.rtc.notification';
const _legacyRingType = 'org.matrix.msc4075.call.notify';
const _declineType = 'org.matrix.msc4310.rtc.decline';
const _stableDeclineType = 'm.rtc.decline';
const _memberType = 'org.matrix.msc3401.call.member';

class _FakeUser extends Fake implements User {
  _FakeUser(this.id);

  @override
  final String id;

  @override
  Uri? get avatarUrl => Uri.parse('mxc://hs.test/${id.localpart}');

  @override
  String calcDisplayname({
    bool? formatLocalpart,
    bool? mxidLocalPartFallback,
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  }) => 'Name of $id';
}

class _FakeRoom extends Fake implements Room {
  var isEncrypted = false;

  @override
  String get id => '!room:hs.test';

  @override
  bool get encrypted => isEncrypted;

  /// The other user of a direct chat, null for a group.
  String? dmUser;

  /// What the server says of the room: the members who joined. Null when
  /// the server said nothing yet.
  int? joinedCount = 3;

  @override
  String? get directChatMatrixID => dmUser;

  @override
  bool get isDirectChat => dmUser != null;

  @override
  RoomSummary get summary => RoomSummary.fromJson({
    if (joinedCount case final count?) 'm.joined_member_count': count,
  });

  @override
  Membership membership = Membership.join;

  var displayName = 'General';

  Uri? avatarUri;

  @override
  String getLocalizedDisplayname([
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  ]) => displayName;

  @override
  Uri? get avatar => avatarUri;

  @override
  User unsafeGetUserFromMemoryOrFallback(String mxid) => _FakeUser(mxid);

  @override
  String? get roomVersion => '10';

  @override
  Map<String, Map<String, StrippedStateEvent>> states = {};

  /// The states of a partial room still in the store: in [states] only once
  /// the room is loaded.
  Map<String, Map<String, StrippedStateEvent>>? notLoaded;

  /// When set, the room cannot be loaded from the store.
  Exception? loadFailure;

  /// When set, the store answers only once it completes.
  Completer<void>? loadGate;

  @override
  Future<void> postLoad() async {
    await loadGate?.future;
    if (loadFailure case final error?) throw error;
    states = {...states, ...?notLoaded};
    notLoaded = null;
  }
}

typedef _Sent = ({String roomId, String type, Map<String, Object?> content});

typedef _Who = ({String user, String device});

const _alice = (user: '@alice:hs.test', device: 'DEV');
const _bobHere = (user: '@bob:hs.test', device: 'DEV');
const _bobPhone = (user: '@bob:hs.test', device: 'PHONE');
const _bobThisDevice = (user: '@bob:hs.test', device: 'BOB');

/// An event received from the sync, with the defaults of a ring from Alice.
class _Incoming {
  String type = _ringType;
  Map<String, Object?> content = {};
  String id = r'$event';
  String sender = _alice.user;
  DateTime? at;
  String? stateKey;

  Event toEvent(Room room) => Event(
    content: content,
    type: type,
    eventId: id,
    senderId: sender,
    originServerTs: at ?? DateTime.now(),
    stateKey: stateKey,
    room: room,
  );
}

class _Ring {
  String id = r'$ring';
  String sender = _alice.user;
  String type = _ringType;
  DateTime? at;
  Map<String, Object?> extra = {};
  String intent = 'video';

  _Incoming get incoming => _Incoming()
    ..type = type
    ..id = id
    ..sender = sender
    ..at = at
    ..content = {
      'slot_id': 'm.call#',
      if (type == _legacyRingType)
        'notify_type': 'ring'
      else
        'notification_type': 'ring',
      'm.call.intent': intent,
      'm.mentions': {
        'user_ids': [_bobHere.user],
      },
      // A legacy `call.notify` has no sender_ts.
      if (type != _legacyRingType)
        'sender_ts': (at ?? DateTime.now()).millisecondsSinceEpoch,
      ...extra,
    };
}

class _Decline {
  String ringId = r'$ring';
  String sender = _bobHere.user;
  String type = _declineType;

  _Incoming get incoming => _Incoming()
    ..type = type
    ..id = r'$decline'
    ..sender = sender
    ..content = {
      'm.relates_to': {'rel_type': 'm.reference', 'event_id': ringId},
    };
}

/// A push rule as the tests describe it.
typedef _RuleSpec = ({
  String id,
  List<Object?> actions,
  List<Map<String, Object?>> conditions,
});

typedef _PushRule = ({
  PushRuleKind kind,
  String id,
  List<Object?> actions,
  List<Map<String, Object?>> conditions,
});

class _FakeClient extends Fake implements Client {
  final room = _FakeRoom();
  final sent = <_Sent>[];
  final pushRules = <_PushRule>[];
  PushRuleSet? rules;

  /// When set, the server refuses what is sent: messages and push rules.
  Exception? failure;

  /// What is sent from now on reaches the server only once this completes.
  Completer<void>? sendGate;

  /// False: the room is unknown to the client, as after a sync that lost it.
  var knowsRoom = true;

  @override
  final CachedStreamController<Event> onTimelineEvent =
      CachedStreamController();

  @override
  final CachedStreamController<SyncUpdate> onSync = CachedStreamController();

  @override
  String? get userID => '@bob:hs.test';

  @override
  String? get deviceID => 'BOB';

  @override
  Room? getRoomById(String id) => knowsRoom ? room : null;

  @override
  String generateUniqueTransactionId() => 'txn';

  @override
  Future<String> sendMessage(
    String roomId,
    String eventType,
    String txnId,
    Map<String, Object?> body,
  ) async {
    final gate = sendGate;
    await gate?.future;
    if (failure case final error?) throw error;
    final id = sendIds.isEmpty ? r'$sent' : sendIds.removeAt(0);
    final queued = sendGates.isEmpty ? null : sendGates.removeAt(0);
    await queued?.future;
    sent.add((roomId: roomId, type: eventType, content: body));
    return id;
  }

  /// The ids the next sends get, in order; `$sent` once empty.
  final sendIds = <String>[];

  /// The next sends answer only once these complete, in order.
  final sendGates = <Completer<void>?>[];

  @override
  PushRuleSet? get globalPushRules => rules;

  @override
  Future<void> setPushRule(
    PushRuleKind kind,
    String ruleId,
    List<Object?> actions, {
    String? before,
    String? after,
    List<PushCondition>? conditions,
    String? pattern,
  }) async {
    if (failure case final error?) throw error;
    pushRules.add((
      kind: kind,
      id: ruleId,
      actions: actions,
      conditions: [for (final c in conditions ?? <PushCondition>[]) c.toJson()],
    ));
  }

  EventContext context = EventContext(state: []);

  Exception? contextFailure;

  ({String roomId, String eventId, String? filter})? contextRequest;

  @override
  Future<EventContext> getEventContext(
    String roomId,
    String eventId, {
    int? limit,
    String? filter,
  }) async {
    contextRequest = (roomId: roomId, eventId: eventId, filter: filter);
    if (contextFailure case final error?) throw error;
    return context;
  }

  void receive(_Incoming incoming) =>
      onTimelineEvent.add(incoming.toEvent(room));

  void ring([_Ring? ring]) => receive((ring ?? _Ring()).incoming);

  void decline([_Decline? decline]) =>
      receive((decline ?? _Decline()).incoming);

  void membership(_Who who) => receive(
    _Incoming()
      ..type = _memberType
      ..id = r'$member'
      ..sender = who.user
      ..stateKey = '_${who.user}_${who.device}_m.call'
      ..content = {'application': 'm.call', 'device_id': who.device},
  );
}

StrippedStateEvent _member(_Who who, {Map<String, Object?>? content}) =>
    StrippedStateEvent(
      type: _memberType,
      senderId: who.user,
      stateKey: '_${who.user}_${who.device}_m.call',
      content: content ?? {'application': 'm.call', 'device_id': who.device},
    );

/// The call members of a room state.
Map<String, Map<String, StrippedStateEvent>> _callMembers(
  List<StrippedStateEvent> members,
) => {
  _memberType: {for (final member in members) member.stateKey!: member},
};

/// A membership as the room state holds it once synced, with its server time.
Event _memberEvent(
  _Who who, {
  required DateTime at,
  Map<String, Object?>? content,
  String id = r'$state',
}) => Event(
  content: content ?? {'application': 'm.call', 'device_id': who.device},
  type: _memberType,
  eventId: id,
  senderId: who.user,
  originServerTs: at,
  stateKey: '_${who.user}_${who.device}_m.call',
  room: _FakeRoom(),
);

void main() {
  late _FakeClient client;
  late MatrixRtcDatasourceImpl datasource;

  setUp(() {
    client = _FakeClient();
    datasource = MatrixRtcDatasourceImpl(client);
  });

  group('sendRing', () {
    test(
      'the ring mentions nobody, so no room mention rule takes it',
      () async {
        client.room
          ..dmUser = _alice.user
          ..joinedCount = 2;
        final before = DateTime.now().millisecondsSinceEpoch;

        await datasource.sendRing(_videoJoin, membershipEventId: r'$member');

        final after = DateTime.now().millisecondsSinceEpoch;
        final sent = client.sent.single;
        expect(sent.roomId, '!room:hs.test');
        expect(sent.type, 'org.matrix.msc4075.rtc.notification');
        final senderTs = sent.content['sender_ts'];
        expect(senderTs, isA<int>());
        expect(senderTs as int, inInclusiveRange(before, after));
        expect({...sent.content}..remove('sender_ts'), {
          'slot_id': 'm.call#ROOM',
          'notification_type': 'ring',
          'lifetime': 60000,
          'm.mentions': <String, Object?>{},
          'm.relates_to': {'rel_type': 'm.reference', 'event_id': r'$member'},
          'm.call.intent': 'video',
        });
      },
    );

    // DECISION.md D21: the whole room rings, as Twake Space Chat rings it.
    final rooms = <String, ({String? dmUser, int? joined})>{
      'a direct chat of two': (dmUser: _alice.user, joined: 2),
      'a direct chat with a third member': (dmUser: _alice.user, joined: 3),
      'a direct chat without a partner': (dmUser: '', joined: 1),
      'a group': (dmUser: null, joined: 3),
      'a group whose members the server did not count': (
        dmUser: null,
        joined: null,
      ),
    };

    rooms.forEach((name, room) {
      test('$name rings the whole room', () async {
        client.room
          ..dmUser = room.dmUser
          ..joinedCount = room.joined;

        await datasource.sendRing(_join, membershipEventId: r'$member');

        final content = client.sent.single.content;
        expect(content['notification_type'], 'ring');
        expect(content['m.mentions'], <String, Object?>{});
      });
    });

    test('an audio call says so in its intent', () async {
      await datasource.sendRing(_join, membershipEventId: r'$member');

      expect(client.sent.single.content['m.call.intent'], 'audio');
    });

    test('the ring goes out in the clear, whatever the room', () async {
      client.room.isEncrypted = true;

      await datasource.sendRing(_join, membershipEventId: r'$member');

      // `Room.sendEvent` would encrypt it (and the fake room has no such
      // method): the ring is sent as it is.
      expect(client.sent.single.type, 'org.matrix.msc4075.rtc.notification');
    });
  });

  group('sendCallStarted', () {
    test('notifies with the fields of a ring, as Twake Space Chat', () async {
      final before = DateTime.now().millisecondsSinceEpoch;

      await datasource.sendCallStarted(
        _videoJoin,
        membershipEventId: r'$member',
      );

      final after = DateTime.now().millisecondsSinceEpoch;
      final sent = client.sent.single;
      expect(sent.type, 'org.matrix.msc4075.rtc.notification');
      expect(sent.content['sender_ts'] as int, inInclusiveRange(before, after));
      expect({...sent.content}..remove('sender_ts'), {
        'slot_id': 'm.call#ROOM',
        'notification_type': 'notification',
        'lifetime': 60000,
        'm.mentions': <String, Object?>{},
        'm.relates_to': {'rel_type': 'm.reference', 'event_id': r'$member'},
        'm.call.intent': 'video',
      });
    });

    test('leaving the call writes no call line', () async {
      await datasource.sendCallStarted(_join, membershipEventId: r'$member');
      client.sent.clear();

      datasource.closeCall(_room, endedAt: DateTime.now());
      await datasource.sendCallLine(_room);

      expect(client.sent, isEmpty);
    });
  });

  group('watchRingDeclined', () {
    Future<List<void>> declinesAfter(void Function() receive) async {
      final declines = <void>[];
      await datasource.sendRing(_join, membershipEventId: r'$member');
      final subscription = datasource
          .watchRingDeclined(_room)
          .listen(declines.add);
      receive();
      await pumpEventQueue();
      await subscription.cancel();
      return declines;
    }

    test('the other person declines the ring sent here', () async {
      final declines = await declinesAfter(
        () => client.decline(
          _Decline()
            ..ringId = r'$sent'
            ..sender = _alice.user,
        ),
      );

      expect(declines, hasLength(1));
    });

    test('a decline of another ring is not one of this ring', () async {
      final declines = await declinesAfter(
        () => client.decline(
          _Decline()
            ..ringId = r'$other'
            ..sender = _alice.user,
        ),
      );

      expect(declines, isEmpty);
    });

    test('with no ring sent, a decline relating to nothing is not one', () {
      fakeAsync((async) {
        final declines = <void>[];
        datasource.watchRingDeclined(_room).listen(declines.add);
        client.receive(
          _Incoming()
            ..type = _declineType
            ..content = {},
        );
        async.flushMicrotasks();

        expect(declines, isEmpty);
      });
    });

    test(
      'a ring sent across a leave is not the ring of the next call',
      () async {
        final firstSend = Completer<void>();
        client
          ..sendIds.addAll([r'$old', r'$new'])
          ..sendGates.add(firstSend);
        final old = datasource.sendRing(_join, membershipEventId: r'$m1');
        datasource.leaveMembership(_room).ignore();
        await datasource.sendRing(_join, membershipEventId: r'$m2');
        firstSend.complete();
        await old;

        final declines = <void>[];
        final subscription = datasource
            .watchRingDeclined(_room)
            .listen(declines.add);
        client.decline(
          _Decline()
            ..ringId = r'$new'
            ..sender = _alice.user,
        );
        await pumpEventQueue();
        await subscription.cancel();

        expect(declines, hasLength(1));
      },
    );

    test('a decline of the user, on another device, is not one', () async {
      final declines = await declinesAfter(
        () => client.decline(_Decline()..ringId = r'$sent'),
      );

      expect(declines, isEmpty);
    });
  });

  group('hasOtherMembers', () {
    test('someone else in the call of the room', () {
      client.room.states = {
        _memberType: {'a': _member(_alice)},
      };

      expect(datasource.hasOtherMembers(_room), isTrue);
    });

    test('nobody, or only this device, is nobody else', () {
      expect(datasource.hasOtherMembers(_room), isFalse);

      client.room.states = {
        _memberType: {'a': _member(_bobThisDevice)},
      };
      expect(datasource.hasOtherMembers(_room), isFalse);
    });

    test('the user on another device is already in the call', () {
      client.room.states = {
        _memberType: {'a': _member(_bobPhone)},
      };

      expect(datasource.hasOtherMembers(_room), isTrue);
    });

    test('another user on a device with the id of this one counts', () {
      client.room.states = {
        _memberType: {'a': _member((user: _alice.user, device: 'BOB'))},
      };

      expect(datasource.hasOtherMembers(_room), isTrue);
    });

    test('a membership without created_ts expires from its server time', () {
      final longAgo = DateTime.now().subtract(const Duration(hours: 5));
      client.room.states = {
        _memberType: {
          'a': _memberEvent(
            _alice,
            at: longAgo,
            content: {
              'application': 'm.call',
              'device_id': 'DEV',
              'expires': 14400000,
            },
          ),
        },
      };

      expect(datasource.hasOtherMembers(_room), isFalse);
    });

    test('a recent membership without created_ts is in the call', () {
      client.room.states = {
        _memberType: {
          'a': _memberEvent(
            _alice,
            at: DateTime.now(),
            content: {
              'application': 'm.call',
              'device_id': 'DEV',
              'expires': 14400000,
            },
          ),
        },
      };

      expect(datasource.hasOtherMembers(_room), isTrue);
    });

    test('someone who left is not in the call', () {
      client.room.states = {
        _memberType: {'a': _member(_alice, content: {})},
      };

      expect(datasource.hasOtherMembers(_room), isFalse);
    });

    test('someone who left the room is not in the call', () {
      client.room.states = {
        _memberType: {'a': _member(_alice)},
        EventTypes.RoomMember: {
          _alice.user: StrippedStateEvent(
            type: EventTypes.RoomMember,
            senderId: _alice.user,
            stateKey: _alice.user,
            content: {'membership': 'leave'},
          ),
        },
      };

      expect(datasource.hasOtherMembers(_room), isFalse);
    });

    test('a membership of another application is not in the call', () {
      client.room.states = {
        _memberType: {
          'a': _member(
            _alice,
            content: {'application': 'm.other', 'device_id': 'DEV'},
          ),
        },
      };

      expect(datasource.hasOtherMembers(_room), isFalse);
    });

    test('a membership without expires ends after four hours', () {
      client.room.states = {
        _memberType: {
          'a': _memberEvent(
            _alice,
            at: DateTime.now().subtract(const Duration(hours: 5)),
          ),
        },
      };

      expect(datasource.hasOtherMembers(_room), isFalse);
    });

    test('a membership past its expiry is not in the call', () {
      final longAgo = DateTime.now()
          .subtract(const Duration(hours: 5))
          .millisecondsSinceEpoch;
      client.room.states = {
        _memberType: {
          'a': _member(
            _alice,
            content: {
              'application': 'm.call',
              'device_id': 'DEV',
              'created_ts': longAgo,
              'expires': 14400000,
            },
          ),
        },
      };

      expect(datasource.hasOtherMembers(_room), isFalse);
    });
  });

  group('watchPeople', () {
    test(
      'watchPeople_withSeveralDevices_emitsEachPersonOnceWithoutThisDevice',
      () async {
        // Arrange
        client.room.states = _callMembers([
          _member(_alice),
          _member((user: _alice.user, device: 'TABLET')),
          _member(_bobThisDevice),
          _member(_bobPhone),
        ]);

        // Act
        final people = await datasource.watchPeople(_room).first;

        // Assert
        expect(people, [
          CallPerson(
            userId: _alice.user,
            displayName: 'Name of ${_alice.user}',
            avatarUrl: Uri.parse('mxc://hs.test/alice'),
          ),
          CallPerson(
            userId: _bobHere.user,
            displayName: 'Name of ${_bobHere.user}',
            avatarUrl: Uri.parse('mxc://hs.test/bob'),
          ),
        ]);
      },
    );

    test('watchPeople_whenTheRoomIsPartial_loadsItFirst', () async {
      // Arrange
      client.room.notLoaded = _callMembers([_member(_alice)]);

      // Act
      final people = await datasource.watchPeople(_room).first;

      // Assert
      expect(people.map((person) => person.userId), [_alice.user]);
    });

    test('watchPeople_whenASyncChangesTheCall_emitsAgain', () async {
      // Arrange
      final emitted = <List<String>>[];
      final subscription = datasource
          .watchPeople(_room)
          .listen((people) => emitted.add([for (final p in people) p.userId]));
      await pumpEventQueue();

      // Act
      client.onSync.add(SyncUpdate(nextBatch: 'same'));
      await pumpEventQueue();
      client.room.states = _callMembers([_member(_alice)]);
      client.onSync.add(SyncUpdate(nextBatch: 'joined'));
      await pumpEventQueue();
      await subscription.cancel();

      // Assert
      expect(emitted, [
        <String>[],
        [_alice.user],
      ]);
    });
  });

  group('declineRing', () {
    CallRing ring() => CallRing(
      eventId: r'$ring',
      room: _room,
      senderId: '@alice:hs.test',
      isVideo: true,
      expiresAt: DateTime.now().add(const Duration(seconds: 30)),
    );

    test('the decline relates to the ring and holds nothing else', () async {
      await datasource.declineRing(ring());

      final sent = client.sent.single;
      expect(sent.roomId, '!room:hs.test');
      expect(sent.type, 'org.matrix.msc4310.rtc.decline');
      expect(sent.content, {
        'm.relates_to': {'rel_type': 'm.reference', 'event_id': r'$ring'},
      });
    });

    test('the ring declined here stops at once', () {
      fakeAsync((async) {
        final lists = <List<CallRing>>[];
        datasource.watchRings().listen(lists.add);
        async.flushMicrotasks();
        client.ring();
        async.flushMicrotasks();
        expect(lists.last, hasLength(1));

        datasource.declineRing(lists.last.single);
        async.flushMicrotasks();

        expect(lists.last, isEmpty);
      });
    });
  });

  group('watchRings', () {
    late List<List<CallRing>> lists;

    void listen(FakeAsync async) {
      lists = [];
      datasource.watchRings().listen(lists.add);
      async.flushMicrotasks();
    }

    Iterable<CallRing> everRung() => lists.expand((rings) => rings);

    test('a ring of someone else rings, until it lapses', () {
      fakeAsync((async) {
        listen(async);
        final at = DateTime.now();

        client.ring(_Ring()..at = at);
        async.flushMicrotasks();

        final ring = lists.last.single;
        expect(ring.eventId, r'$ring');
        expect(ring.room, _room);
        expect(ring.senderId, '@alice:hs.test');
        expect(ring.isVideo, isTrue);
        expect(ring.expiresAt.difference(at), const Duration(seconds: 60));

        async.elapse(const Duration(seconds: 61));

        expect(lists.last, isEmpty);
      });
    });

    test('a ring of a group says who calls, where, with their avatar', () {
      fakeAsync((async) {
        listen(async);

        client.ring();
        async.flushMicrotasks();

        final ring = lists.last.single;
        expect(ring.callerName, 'Name of ${_alice.user}');
        expect(ring.roomName, 'General');
        expect(ring.isDirect, isFalse);
        expect(ring.avatarUrl, Uri.parse('mxc://hs.test/alice'));
      });
    });

    test('a ring of a direct chat shows the avatar of the chat', () {
      fakeAsync((async) {
        client.room
          ..dmUser = _alice.user
          ..displayName = 'Alice'
          ..avatarUri = Uri.parse('mxc://hs.test/dm');
        listen(async);

        client.ring();
        async.flushMicrotasks();

        final ring = lists.last.single;
        expect(ring.roomName, 'Alice');
        expect(ring.isDirect, isTrue);
        expect(ring.avatarUrl, Uri.parse('mxc://hs.test/dm'));
      });
    });

    test('an audio call does not ring as a video call', () {
      fakeAsync((async) {
        listen(async);

        client.ring(_Ring()..intent = 'audio');
        async.flushMicrotasks();

        expect(lists.last.single.isVideo, isFalse);
      });
    });

    test('the rings start empty, before any ring', () {
      fakeAsync((async) {
        listen(async);

        expect(lists, [isEmpty]);
      });
    });

    test('without an account the rings are empty, then done', () async {
      final rings = await MatrixRtcDatasourceImpl(null).watchRings().toList();

      expect(rings, [isEmpty]);
    });

    test('the ring of the user is not for the user', () {
      fakeAsync((async) {
        listen(async);

        client.ring(_Ring()..sender = _bobHere.user);
        async.flushMicrotasks();

        expect(everRung(), isEmpty);
      });
    });

    test('a ring already past its lifetime never rings', () {
      fakeAsync((async) {
        listen(async);

        client.ring(
          _Ring()..at = DateTime.now().subtract(const Duration(minutes: 2)),
        );
        async.flushMicrotasks();

        expect(everRung(), isEmpty);
      });
    });

    final lifetimes = <String, ({Map<String, Object?> extra, int seconds})>{
      'the lifetime of the sender counts': (
        extra: {'lifetime': 10000},
        seconds: 10,
      ),
      'the lifetime of the sender counts, up to 120 s': (
        extra: {'lifetime': 3600000},
        seconds: 120,
      ),
      'a lifetime that is no number is 60 s': (
        extra: {'lifetime': 'forever'},
        seconds: 60,
      ),
      'a sender_ts to come cannot make a ring last longer': (
        extra: {
          'sender_ts': DateTime.now()
              .add(const Duration(hours: 1))
              .millisecondsSinceEpoch,
        },
        seconds: 60,
      ),
    };

    lifetimes.forEach((name, expected) {
      test(name, () {
        fakeAsync((async) {
          listen(async);
          final at = DateTime.now();

          client.ring(
            _Ring()
              ..at = at
              ..extra = expected.extra,
          );
          async.flushMicrotasks();

          expect(
            lists.last.single.expiresAt.difference(at),
            Duration(seconds: expected.seconds),
          );
        });
      });
    });

    // A legacy `call.notify` has no sender_ts: the server time counts.
    final legacyRings = <String, ({Duration age, bool rings})>{
      'the earlier name of the ring, without sender_ts, rings too': (
        age: Duration.zero,
        rings: true,
      ),
      'an earlier ring sent long ago, without sender_ts, does not ring': (
        age: const Duration(minutes: 2),
        rings: false,
      ),
    };

    legacyRings.forEach((name, expected) {
      test(name, () {
        fakeAsync((async) {
          listen(async);
          final at = DateTime.now().subtract(expected.age);

          client.ring(
            _Ring()
              ..type = _legacyRingType
              ..at = at,
          );
          async.flushMicrotasks();

          expect([
            for (final ring in everRung()) ring.expiresAt.difference(at),
          ], expected.rings ? [const Duration(seconds: 60)] : isEmpty);
        });
      });
    });

    test('a ring on time by the server rings, whatever the sender clock', () {
      fakeAsync((async) {
        listen(async);
        // Received 20 s after the server time, with a sender clock 15 s
        // behind: on time by the server, past its lifetime by the sender.
        final at = DateTime.now().subtract(const Duration(seconds: 20));
        final senderTs = at.subtract(const Duration(seconds: 15));

        client.ring(
          _Ring()
            ..at = at
            ..extra = {
              'sender_ts': senderTs.millisecondsSinceEpoch,
              'lifetime': 30000,
            },
        );
        async.flushMicrotasks();

        expect(
          [for (final ring in everRung()) ring.expiresAt.difference(at)],
          [const Duration(seconds: 30)],
        );
      });
    });

    test('a notification that is not a ring does not ring', () {
      fakeAsync((async) {
        listen(async);

        client.receive(
          _Incoming()..content = {'notification_type': 'notification'},
        );
        client.receive(
          _Incoming()
            ..type = _legacyRingType
            ..content = {'notify_type': 'notify'},
        );
        async.flushMicrotasks();

        expect(everRung(), isEmpty);
      });
    });

    test('a content that makes no sense is ignored without failing', () {
      fakeAsync((async) {
        final errors = <Object>[];
        lists = [];
        datasource.watchRings().listen(lists.add, onError: errors.add);
        async.flushMicrotasks();

        client.receive(_Incoming());
        client.receive(_Incoming()..content = {'notification_type': 5});
        client.receive(
          _Incoming()
            ..id = r'$odd'
            ..content = {'notification_type': 'ring', 'm.call.intent': 7},
        );
        async.flushMicrotasks();

        expect(errors, isEmpty);
        expect(everRung().where((ring) => ring.eventId != r'$odd'), isEmpty);
      });
    });

    test('the decline of the user, here or elsewhere, stops the ring', () {
      for (final type in [_declineType, _stableDeclineType]) {
        fakeAsync((async) {
          listen(async);
          client.ring();
          async.flushMicrotasks();
          expect(lists.last, hasLength(1), reason: type);

          client.decline(_Decline()..type = type);
          async.flushMicrotasks();

          expect(lists.last, isEmpty, reason: type);
        });
      }
    });

    test('the decline of another callee does not stop the ring', () {
      fakeAsync((async) {
        listen(async);
        client.ring();
        async.flushMicrotasks();

        client.decline(_Decline()..sender = '@carol:hs.test');
        async.flushMicrotasks();

        expect(lists.last, hasLength(1));
      });
    });

    test('the decline of another ring leaves this one ringing', () {
      fakeAsync((async) {
        listen(async);
        client.ring();
        async.flushMicrotasks();

        client.decline(_Decline()..ringId = r'$other');
        async.flushMicrotasks();

        expect(lists.last, hasLength(1));
      });
    });

    test('joining the call, on any device, stops the ring of the room', () {
      fakeAsync((async) {
        listen(async);
        client.ring();
        async.flushMicrotasks();

        client.membership(_bobHere);
        async.flushMicrotasks();

        expect(lists.last, isEmpty);
      });
    });

    test('the membership of someone else leaves the ring', () {
      fakeAsync((async) {
        listen(async);
        client.ring();
        async.flushMicrotasks();

        client.membership(_alice);
        async.flushMicrotasks();

        expect(lists.last, hasLength(1));
      });
    });

    test('a ring that mentions only others does not ring', () {
      fakeAsync((async) {
        listen(async);

        client.ring(
          _Ring()
            ..extra = {
              'm.mentions': {
                'user_ids': ['@carol:hs.test'],
              },
            },
        );
        async.flushMicrotasks();

        expect(everRung(), isEmpty);
      });
    });

    test('a ring that mentions the room rings', () {
      fakeAsync((async) {
        listen(async);

        client.ring(
          _Ring()
            ..extra = {
              'm.mentions': {'user_ids': <String>[], 'room': true},
            },
        );
        async.flushMicrotasks();

        expect(lists.last.single.eventId, r'$ring');
      });
    });

    // DECISION.md D21: a ring of Twake Chat mentions nobody and rings the
    // whole room, as Twake Space Chat reads any ring.
    test('a ring that mentions nobody rings', () {
      fakeAsync((async) {
        listen(async);

        client.ring(_Ring()..extra = {'m.mentions': <String, Object?>{}});
        async.flushMicrotasks();

        expect(lists.last.single.eventId, r'$ring');
      });
    });

    test('a ring without mentions rings', () {
      fakeAsync((async) {
        listen(async);

        client.ring(_Ring()..extra = {'m.mentions': null});
        async.flushMicrotasks();

        expect(lists.last.single.eventId, r'$ring');
      });
    });

    test('an expired membership of this device does not silence a ring', () {
      fakeAsync((async) {
        final longAgo = DateTime.now()
            .subtract(const Duration(hours: 5))
            .millisecondsSinceEpoch;
        client.room.states = {
          _memberType: {
            'a': _member(
              _bobThisDevice,
              content: {
                'application': 'm.call',
                'device_id': 'BOB',
                'created_ts': longAgo,
                'expires': 14400000,
              },
            ),
          },
        };
        listen(async);

        client.ring();
        async.flushMicrotasks();

        expect(lists.last.single.eventId, r'$ring');
      });
    });

    test(
      'joining seen only in the room state (limited sync) ends the ring',
      () {
        fakeAsync((async) {
          listen(async);
          client.ring();
          async.flushMicrotasks();
          expect(lists.last, hasLength(1));

          client.room.states = {
            _memberType: {'a': _member(_bobPhone)},
          };
          client.onSync.add(SyncUpdate(nextBatch: 'next'));
          async.flushMicrotasks();

          expect(lists.last, isEmpty);
        });
      },
    );

    test('a call this device is already in does not ring', () {
      fakeAsync((async) {
        client.room.states = {
          _memberType: {'a': _member(_bobThisDevice)},
        };
        listen(async);

        client.ring();
        async.flushMicrotasks();

        expect(everRung(), isEmpty);
      });
    });
  });

  group('CallRingTracker.ringFor, read from a push', () {
    CallRing? ringFor(_Ring ring) =>
        CallRingTracker.ringFor(ring.incoming.toEvent(client.room), client);

    test('a ring of someone else rings until its lifetime', () {
      final at = DateTime.now();

      final ring = ringFor(_Ring()..at = at);

      expect(ring?.eventId, r'$ring');
      expect(ring?.senderId, _alice.user);
      expect(ring?.expiresAt, at.add(const Duration(seconds: 60)));
    });

    test('a ring of this account does not ring', () {
      expect(ringFor(_Ring()..sender = _bobHere.user), isNull);
    });

    test('a ring that lapsed before the push came does not ring', () {
      final lapsed = DateTime.now().subtract(const Duration(minutes: 2));

      expect(ringFor(_Ring()..at = lapsed), isNull);
    });

    test('a ring that names other people only does not ring', () {
      final ring = _Ring()
        ..extra = {
          'm.mentions': {
            'user_ids': ['@carol:hs.test'],
          },
        };

      expect(ringFor(ring), isNull);
    });

    test('a notification that does not ring does not ring', () {
      final ring = _Ring()..extra = {'notification_type': 'notification'};

      expect(ringFor(ring), isNull);
    });
  });

  group('CallRingTracker.stillRings, read from a push', () {
    final at = DateTime.now();

    Future<bool> stillRings() => CallRingTracker.stillRings(
      (_Ring()
            ..at = at
            ..extra = {
              'm.relates_to': {'rel_type': 'm.reference', 'event_id': r'$call'},
            })
          .incoming
          .toEvent(client.room),
      client,
    );

    Future<bool> legacyStillRings() => CallRingTracker.stillRings(
      (_Ring()
            ..at = at
            ..type = _legacyRingType)
          .incoming
          .toEvent(client.room),
      client,
    );

    MatrixEvent member(
      _Who who, {
      String id = r'$call',
      bool left = false,
      String application = 'm.call',
      DateTime? sentAt,
    }) => MatrixEvent(
      type: _memberType,
      content: left
          ? {}
          : {'application': application, 'device_id': who.device},
      senderId: who.user,
      stateKey: '_${who.user}_${who.device}_m.call',
      eventId: id,
      originServerTs: sentAt ?? at,
    );

    MatrixEvent decline(String sender, {String ringId = r'$ring'}) =>
        MatrixEvent(
          type: _declineType,
          content: {
            'm.relates_to': {'rel_type': 'm.reference', 'event_id': ringId},
          },
          senderId: sender,
          eventId: r'$decline',
          originServerTs: at,
        );

    test(
      'asks the server for the call members and declines of the ring',
      () async {
        await stillRings();

        expect(client.contextRequest?.roomId, _room.id);
        expect(client.contextRequest?.eventId, r'$ring');
        expect(client.contextRequest?.filter, contains(_memberType));
        expect(client.contextRequest?.filter, contains(_declineType));
        expect(client.contextRequest?.filter, contains(_stableDeclineType));
      },
    );

    test('rings while the caller is in the call', () async {
      client.context = EventContext(state: [member(_alice)]);

      expect(await stillRings(), isTrue);
    });

    test('does not ring once the caller hung up', () async {
      client.context = EventContext(
        state: [member(_alice, id: r'$hangup', left: true)],
      );

      expect(await stillRings(), isFalse);
    });

    test('rings a legacy ring while the caller is in the call', () async {
      client.context = EventContext(state: [member(_alice)]);

      expect(await legacyStillRings(), isTrue);
    });

    test('does not ring a legacy ring once the caller hung up', () async {
      client.context = EventContext(
        state: [member(_alice, id: r'$hangup', left: true)],
      );

      expect(await legacyStillRings(), isFalse);
    });

    test(
      'rings a legacy ring over a membership the caller left before it',
      () async {
        client.context = EventContext(
          state: [
            member(
              _alice,
              id: r'$earlier',
              left: true,
              sentAt: at.subtract(const Duration(minutes: 10)),
            ),
          ],
        );

        expect(await legacyStillRings(), isTrue);
      },
    );

    test('does not ring once answered on another device', () async {
      client.context = EventContext(
        state: [
          member(_alice),
          member(_bobPhone, id: r'$answer'),
        ],
      );

      expect(await stillRings(), isFalse);
    });

    test('rings when another device is in another application', () async {
      client.context = EventContext(
        state: [
          member(_alice),
          member(_bobPhone, id: r'$other', application: 'm.other'),
        ],
      );

      expect(await stillRings(), isTrue);
    });

    test(
      'rings when another device kept a membership without expiry over four hours',
      () async {
        client.context = EventContext(
          state: [
            member(_alice),
            member(
              _bobPhone,
              id: r'$stale',
              sentAt: at.subtract(const Duration(hours: 5)),
            ),
          ],
        );

        expect(await stillRings(), isTrue);
      },
    );

    test(
      'does not ring once answered on another device that left since',
      () async {
        client.context = EventContext(
          state: [
            member(_alice),
            member(_bobPhone, id: r'$leave', left: true),
          ],
          eventsAfter: [
            member(_bobPhone, id: r'$answer'),
            member(_bobPhone, id: r'$leave', left: true),
          ],
        );

        expect(await stillRings(), isFalse);
      },
    );

    test('does not ring once declined on another device', () async {
      client.context = EventContext(
        state: [member(_alice)],
        eventsAfter: [decline(_bobPhone.user)],
      );

      expect(await stillRings(), isFalse);
    });

    test('rings when someone else declined', () async {
      client.context = EventContext(
        state: [member(_alice)],
        eventsAfter: [decline('@carol:hs.test')],
      );

      expect(await stillRings(), isTrue);
    });

    test('rings when the account declined another ring', () async {
      client.context = EventContext(
        state: [member(_alice)],
        eventsAfter: [decline(_bobPhone.user, ringId: r'$other')],
      );

      expect(await stillRings(), isTrue);
    });

    test('rings when the server gives no state', () async {
      client.context = EventContext();

      expect(await stillRings(), isTrue);
    });

    test('rings when the request fails', () async {
      client.contextFailure = Exception('offline');

      expect(await stillRings(), isTrue);
    });
  });

  group('watchMissedCalls', () {
    late List<MissedCall> missed;

    void listen(FakeAsync async) {
      missed = [];
      datasource.watchMissedCalls().listen(missed.add);
      async.flushMicrotasks();
    }

    test('a ring that lapsed unanswered is a missed call', () {
      fakeAsync((async) {
        listen(async);
        final at = DateTime.now();
        client.ring(_Ring()..at = at);
        async.flushMicrotasks();
        expect(missed, isEmpty);

        async.elapse(const Duration(seconds: 61));

        final call = missed.single;
        expect(call.ringEventId, r'$ring');
        expect(call.room, _room);
        expect(call.callerId, '@alice:hs.test');
        expect(call.isVideo, isTrue);
        expect(
          call.sentAt.difference(at).abs(),
          lessThan(const Duration(seconds: 1)),
        );
      });
    });

    test('a ring the user declined is not missed', () {
      fakeAsync((async) {
        listen(async);
        client.ring();
        async.flushMicrotasks();
        client.decline();
        async.flushMicrotasks();

        async.elapse(const Duration(seconds: 61));

        expect(missed, isEmpty);
      });
    });

    test('a call the user joined is not missed', () {
      fakeAsync((async) {
        listen(async);
        client.ring();
        async.flushMicrotasks();
        client.membership(_bobHere);
        async.flushMicrotasks();

        async.elapse(const Duration(seconds: 61));

        expect(missed, isEmpty);
      });
    });

    test('the ring of the user is no missed call of the user', () {
      fakeAsync((async) {
        listen(async);
        client.ring(_Ring()..sender = _bobHere.user);
        async.flushMicrotasks();

        async.elapse(const Duration(seconds: 61));

        expect(missed, isEmpty);
      });
    });

    test('a ring already lapsed when it arrives is not announced again', () {
      fakeAsync((async) {
        listen(async);

        client.ring(
          _Ring()..at = DateTime.now().subtract(const Duration(minutes: 5)),
        );
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 61));

        expect(missed, isEmpty);
      });
    });
  });

  group('a sync while it rings', () {
    late List<List<CallRing>> lists;
    late List<MissedCall> missed;

    void ring(FakeAsync async, [_Ring? call]) {
      lists = [];
      missed = [];
      datasource.watchRings().listen(lists.add);
      datasource.watchMissedCalls().listen(missed.add);
      async.flushMicrotasks();
      client.ring(call);
      async.flushMicrotasks();
    }

    void sync(FakeAsync async) {
      client.onSync.add(SyncUpdate(nextBatch: 'next'));
      async.flushMicrotasks();
    }

    void syncWith(FakeAsync async, List<StrippedStateEvent> members) {
      client.room.states = _callMembers(members);
      sync(async);
    }

    Iterable<String> missedRings() => missed.map((call) => call.ringEventId);

    test('the user left the room: it rings no more, no missed call', () {
      fakeAsync((async) {
        ring(async);
        client.room.membership = Membership.leave;

        sync(async);

        expect(lists.last, isEmpty);
        expect(missedRings(), isEmpty);
      });
    });

    test('the leave of the user in the timeline stops its ring', () {
      fakeAsync((async) {
        ring(async);

        client.receive(
          _Incoming()
            ..type = 'm.room.member'
            ..id = r'$leave'
            ..sender = _bobHere.user
            ..stateKey = _bobHere.user
            ..content = {'membership': 'leave'},
        );
        async.flushMicrotasks();

        expect(lists.last, isEmpty);
        expect(missedRings(), isEmpty);
      });
    });

    test('someone else leaving the room leaves the ring ringing', () {
      fakeAsync((async) {
        ring(async);

        client.receive(
          _Incoming()
            ..type = 'm.room.member'
            ..id = r'$leave'
            ..sender = _alice.user
            ..stateKey = _alice.user
            ..content = {'membership': 'leave'},
        );
        async.flushMicrotasks();

        expect(lists.last, hasLength(1));
      });
    });

    // Each sync gives the call members of the room state at that time.
    final cases =
        <
          String,
          ({
            List<List<StrippedStateEvent>> syncs,
            bool knowsRoom,
            bool ringsOn,
            bool missed,
          })
        >{
          'the caller still in the call: it rings on': (
            syncs: [
              [_member(_alice)],
            ],
            knowsRoom: true,
            ringsOn: true,
            missed: false,
          ),
          'the caller seen in the call, then gone: the ring stops, missed': (
            syncs: [
              [_member(_alice)],
              [_member(_alice, content: {})],
            ],
            knowsRoom: true,
            ringsOn: false,
            missed: true,
          ),
          'nobody seen in the call yet: it rings on to its end': (
            syncs: [
              [],
              [_member(_alice, content: {})],
            ],
            knowsRoom: true,
            ringsOn: true,
            missed: false,
          ),
          'the user joined on another device: the ring stops, not missed': (
            syncs: [
              [_member(_alice), _member(_bobPhone)],
            ],
            knowsRoom: true,
            ringsOn: false,
            missed: false,
          ),
          'a room the client does not know: it rings on': (
            syncs: [[]],
            knowsRoom: false,
            ringsOn: true,
            missed: false,
          ),
        };

    cases.forEach((name, expected) {
      test(name, () {
        fakeAsync((async) {
          ring(async);
          client.knowsRoom = expected.knowsRoom;

          for (final members in expected.syncs) {
            syncWith(async, members);
          }

          expect(lists.last, hasLength(expected.ringsOn ? 1 : 0));
          expect(missedRings(), [if (expected.missed) r'$ring']);

          // A ring that stopped is never missed again when it lapses; one
          // that rings on is missed at its end.
          async.elapse(const Duration(seconds: 61));
          expect(
            missed,
            hasLength(expected.missed || expected.ringsOn ? 1 : 0),
          );
        });
      });
    });

    test('a partial room is loaded before its call is judged', () {
      fakeAsync((async) {
        ring(async);
        // Only the store knows that the user joined on another device.
        client.room.notLoaded = _callMembers([
          _member(_alice),
          _member(_bobPhone),
        ]);

        sync(async);

        expect(lists.last, isEmpty);
        expect(missedRings(), isEmpty);
      });
    });

    test('a room that cannot be loaded leaves the ring ringing', () {
      fakeAsync((async) {
        ring(async);
        syncWith(async, [_member(_alice)]);
        client.room.loadFailure = Exception('store closed');

        syncWith(async, [_member(_alice, content: {})]);

        expect(lists.last, hasLength(1));
        expect(missedRings(), isEmpty);
        async.elapse(const Duration(seconds: 61));
        expect(missedRings(), [r'$ring']);
      });
    });

    // The check of a sync waits on the store; the listener goes meanwhile.
    final lateChecks = <String, ({List<StrippedStateEvent> then})>{
      'the caller hung up while the room loaded: nothing after dispose': (
        then: [_member(_alice, content: {})],
      ),
      'the user joined elsewhere while the room loaded: nothing after dispose':
          (then: [_member(_alice), _member(_bobPhone)]),
    };

    lateChecks.forEach((name, expected) {
      test(name, () {
        final errors = <Object>[];
        fakeAsync((async) {
          runZonedGuarded(() {
            ring(async);
            syncWith(async, [_member(_alice)]);
            final store = client.room.loadGate = Completer<void>();
            syncWith(async, expected.then);
            final seen = (rings: lists.length, missed: missed.length);

            datasource.dispose();
            store.complete();
            async.flushMicrotasks();

            expect((rings: lists.length, missed: missed.length), seen);
          }, (error, _) => errors.add(error));
        });
        expect(errors, isEmpty);
      });
    });

    // The ring relates to the membership the caller joined with. A device
    // that syncs after the caller hung up (join, ring and leave in one batch,
    // as when the app opens from the push) never sees the caller live.
    group('the membership the ring relates to', () {
      const charlie = (user: '@charlie:hs.test', device: 'DEV');

      _Ring relatedRing(String type) => _Ring()
        ..type = type
        ..extra = {
          'm.relates_to': {'rel_type': 'm.reference', 'event_id': r'$join'},
        };

      Event aliceJoin() =>
          _memberEvent(_alice, at: DateTime.now(), id: r'$join');

      Event leave(_Who who) =>
          _memberEvent(who, at: DateTime.now(), content: {}, id: r'$leave');

      for (final type in [_ringType, _legacyRingType]) {
        test(
          'replaced by a leave of the caller: the ring stops at once, missed '
          '($type)',
          () {
            fakeAsync((async) {
              ring(async, relatedRing(type));
              expect(lists.last, hasLength(1));

              syncWith(async, [leave(_alice)]);

              expect(lists.last, isEmpty);
              expect(missedRings(), [r'$ring']);
              // Missed once, not again at the end of its lifetime.
              async.elapse(const Duration(seconds: 61));
              expect(missedRings(), [r'$ring']);
            });
          },
        );
      }

      test('a leave known only once the room is loaded stops the ring', () {
        fakeAsync((async) {
          ring(async, relatedRing(_ringType));
          client.room.notLoaded = _callMembers([leave(_alice)]);

          sync(async);

          expect(lists.last, isEmpty);
          expect(missedRings(), [r'$ring']);
        });
      });

      final ringsOn = <String, List<StrippedStateEvent>>{
        'still the current state of the caller: it rings on': [aliceJoin()],
        'no membership of the caller yet: it rings on': [],
        'replaced by a new live membership of the caller: it rings on': [
          _memberEvent(_alice, at: DateTime.now(), id: r'$rejoin'),
        ],
        'the leave of someone else: it rings on': [leave(charlie)],
      };

      ringsOn.forEach((name, members) {
        test(name, () {
          fakeAsync((async) {
            ring(async, relatedRing(_ringType));

            syncWith(async, members);

            expect(lists.last, hasLength(1));
            expect(missedRings(), isEmpty);
            async.elapse(const Duration(seconds: 61));
            expect(lists.last, isEmpty);
            expect(missedRings(), [r'$ring']);
          });
        });
      });
    });
  });

  group('ensureCallRingPushRules', () {
    const ringConditions = [
      {
        'kind': 'event_match',
        'key': 'type',
        'pattern': 'org.matrix.msc4075.rtc.notification',
      },
      {
        'kind': 'event_match',
        'key': 'content.notification_type',
        'pattern': 'ring',
      },
    ];
    const legacyConditions = [
      {
        'kind': 'event_match',
        'key': 'type',
        'pattern': 'org.matrix.msc4075.call.notify',
      },
      {'kind': 'event_match', 'key': 'content.notify_type', 'pattern': 'ring'},
    ];
    const ringActions = [
      'notify',
      {'set_tweak': 'sound', 'value': 'ring'},
    ];
    const quietActions = [
      'notify',
      {'set_tweak': 'sound', 'value': 'default'},
    ];

    const ringRule = (
      id: 'app.twake.chat.call_ring',
      actions: ringActions,
      conditions: ringConditions,
    );
    const legacyRule = (
      id: 'app.twake.chat.call_ring_legacy',
      actions: ringActions,
      conditions: legacyConditions,
    );
    const quietRule = (
      id: 'app.twake.chat.call_quiet',
      actions: quietActions,
      conditions: [
        {
          'kind': 'event_match',
          'key': 'type',
          'pattern': 'org.matrix.msc4075.rtc.notification',
        },
        {
          'kind': 'event_match',
          'key': 'content.notification_type',
          'pattern': 'notification',
        },
      ],
    );
    const quietLegacyRule = (
      id: 'app.twake.chat.call_quiet_legacy',
      actions: quietActions,
      conditions: [
        {
          'kind': 'event_match',
          'key': 'type',
          'pattern': 'org.matrix.msc4075.call.notify',
        },
        {
          'kind': 'event_match',
          'key': 'content.notify_type',
          'pattern': 'notify',
        },
      ],
    );
    final allIds = [
      for (final r in [ringRule, legacyRule, quietRule, quietLegacyRule]) r.id,
    ];

    PushRule rule(_RuleSpec spec) => PushRule(
      actions: spec.actions,
      conditions: [for (final c in spec.conditions) PushCondition.fromJson(c)],
      default$: false,
      enabled: true,
      ruleId: spec.id,
    );

    test(
      'a session without the rules gets all four, as underride rules',
      () async {
        client.rules = PushRuleSet(underride: []);

        await datasource.ensureCallRingPushRules();

        expect(
          {
            for (final r in client.pushRules)
              r.id: {
                'kind': r.kind,
                'actions': r.actions,
                'conditions': r.conditions,
              },
          },
          {
            for (final r in [ringRule, legacyRule, quietRule, quietLegacyRule])
              r.id: {
                'kind': PushRuleKind.underride,
                'actions': r.actions,
                'conditions': r.conditions,
              },
          },
        );
      },
    );

    test('push rules not synced yet: set once a sync brings them', () async {
      client.rules = null;

      final ensuring = datasource.ensureCallRingPushRules();
      await pumpEventQueue();
      expect(client.pushRules, isEmpty);
      client.rules = PushRuleSet(underride: []);
      client.onSync.add(SyncUpdate(nextBatch: 'next'));
      await ensuring;

      expect(client.pushRules.map((r) => r.id), allIds);
    });

    test('push rules synced late: set all the same, however late', () {
      fakeAsync((async) {
        client = _FakeClient()..rules = null;
        datasource = MatrixRtcDatasourceImpl(client);
        Object? failure;
        var isDone = false;
        datasource.ensureCallRingPushRules().then<void>(
          (_) => isDone = true,
          onError: (Object error) {
            failure = error;
          },
        );
        async.elapse(const Duration(minutes: 5));
        client.rules = PushRuleSet(underride: []);
        client.onSync.add(SyncUpdate(nextBatch: 'next'));
        async.elapse(const Duration(seconds: 1));

        expect(failure, isNull);
        expect(isDone, isTrue);
        expect(client.pushRules.map((r) => r.id), allIds);
      });
    });

    test('disposed before any sync: the wait ends, nothing is set', () {
      fakeAsync((async) {
        client = _FakeClient()..rules = null;
        datasource = MatrixRtcDatasourceImpl(client);
        var isDone = false;
        datasource.ensureCallRingPushRules().then<void>((_) => isDone = true);
        async.flushMicrotasks();

        datasource.dispose();
        async.elapse(const Duration(seconds: 1));

        expect(isDone, isTrue);
        expect(client.pushRules, isEmpty);
      });
    });

    const otherActions = (
      id: 'app.twake.chat.call_ring',
      actions: ['notify'],
      conditions: ringConditions,
    );
    final otherConditions = (
      id: ringRule.id,
      actions: ringActions,
      conditions: [ringConditions.first],
    );

    // A rule already there belongs to whoever set it: it is never rewritten.
    final present = <String, ({List<_RuleSpec> there, List<String> added})>{
      'rules already there, as they should be, cost no request': (
        there: [ringRule, legacyRule, quietRule, quietLegacyRule],
        added: [],
      ),
      'a rule with other actions is left as it is': (
        there: [otherActions, legacyRule, quietRule, quietLegacyRule],
        added: [],
      ),
      'a rule with other conditions is left as it is': (
        there: [otherConditions, legacyRule, quietRule, quietLegacyRule],
        added: [],
      ),
      'only the missing rules are added, the one that differs left alone': (
        there: [otherActions],
        added: [legacyRule.id, quietRule.id, quietLegacyRule.id],
      ),
      'the quiet rules are added next to the ring rules already there': (
        there: [ringRule, legacyRule],
        added: [quietRule.id, quietLegacyRule.id],
      ),
    };

    present.forEach((name, expected) {
      test(name, () async {
        client.rules = PushRuleSet(
          underride: [for (final spec in expected.there) rule(spec)],
        );

        await datasource.ensureCallRingPushRules();

        expect(client.pushRules.map((r) => r.id), expected.added);
      });
    });
  });

  group('sendCallLine', () {
    const callLineType = 'app.twake.chat.call';

    Future<void> ringThenLeave({bool answered = false}) async {
      client.room.dmUser = _alice.user;
      await datasource.sendRing(_videoJoin, membershipEventId: r'$member');
      if (answered) {
        client.room.states = _callMembers([_member(_alice)]);
        client.onSync.add(SyncUpdate(nextBatch: 'next'));
        await Future<void>.delayed(Duration.zero);
      }
      datasource.closeCall(_room, endedAt: DateTime.now());
      await datasource.sendCallLine(_room);
    }

    test(
      'the caller writes the line of an answered call, in the clear',
      () async {
        client.room.isEncrypted = true;

        await ringThenLeave(answered: true);

        final line = client.sent.last;
        expect(line.type, callLineType);
        final content = line.content;
        expect(content['intent'], 'video');
        expect(content['m.relates_to'], {
          'rel_type': 'm.reference',
          'event_id': r'$sent',
        });
        final startedTs = content['started_ts']! as int;
        final answeredTs = content['answered_ts']! as int;
        final endedTs = content['ended_ts']! as int;
        expect(startedTs, lessThanOrEqualTo(answeredTs));
        expect(answeredTs, lessThanOrEqualTo(endedTs));
      },
    );

    test('a call nobody answered has no answer', () async {
      await ringThenLeave();

      final content = client.sent.last.content;
      expect(client.sent.last.type, callLineType);
      expect(content.containsKey('answered_ts'), isFalse);
    });

    test('another device of the user does not answer the call', () async {
      client.room.dmUser = _alice.user;
      await datasource.sendRing(_videoJoin, membershipEventId: r'$member');
      client.room.states = _callMembers([_member(_bobPhone)]);
      client.onSync.add(SyncUpdate(nextBatch: 'next'));
      await Future<void>.delayed(Duration.zero);

      datasource.closeCall(_room, endedAt: DateTime.now());
      await datasource.sendCallLine(_room);

      expect(client.sent.last.content.containsKey('answered_ts'), isFalse);
    });

    test('a call is written once', () async {
      await ringThenLeave();
      datasource.closeCall(_room, endedAt: DateTime.now());
      await datasource.sendCallLine(_room);

      expect(
        client.sent.where((sent) => sent.type == callLineType),
        hasLength(1),
      );
    });

    test('a hang-up during the ring send writes the line once the ring is '
        'sent', () async {
      client.room.dmUser = _alice.user;
      final gate = client.sendGate = Completer<void>();
      final ringing = datasource.sendRing(
        _videoJoin,
        membershipEventId: r'$member',
      );
      final endedAt = DateTime.now();
      datasource.closeCall(_room, endedAt: endedAt);
      await datasource.sendCallLine(_room);
      expect(client.sent, isEmpty);

      gate.complete();
      await ringing;

      expect(client.sent.map((sent) => sent.type), [
        'org.matrix.msc4075.rtc.notification',
        callLineType,
      ]);
      final content = client.sent.last.content;
      expect(content['ended_ts'], endedAt.millisecondsSinceEpoch);
      expect(content.containsKey('answered_ts'), isFalse);
    });

    test('a ring not sent writes no line', () async {
      client.room.dmUser = _alice.user;
      final gate = client.sendGate = Completer<void>();
      final ringing = datasource.sendRing(
        _videoJoin,
        membershipEventId: r'$member',
      );
      datasource.closeCall(_room, endedAt: DateTime.now());
      await datasource.sendCallLine(_room);
      client.failure = Exception('M_FORBIDDEN');

      gate.complete();
      await expectLater(ringing, throwsA(isA<Exception>()));

      client
        ..failure = null
        ..sendGate = null;
      datasource.closeCall(_room, endedAt: DateTime.now());
      await datasource.sendCallLine(_room);
      expect(client.sent, isEmpty);
    });

    group('a hang-up then a redial while the first ring is sending', () {
      late Completer<void> firstGate;
      late Completer<void> redialGate;
      late Future<void> firstRing;
      late Future<void> redialRing;

      setUp(() async {
        client.room.dmUser = _alice.user;
        firstGate = client.sendGate = Completer<void>();
        firstRing = datasource.sendRing(
          _videoJoin,
          membershipEventId: r'$member',
        );
        datasource.closeCall(_room, endedAt: DateTime.now());
        await datasource.sendCallLine(_room);
        redialGate = client.sendGate = Completer<void>();
        redialRing = datasource.sendRing(
          _videoJoin,
          membershipEventId: r'$member',
        );
        client.sendGate = null;
      });

      test('the first ring sent late writes the first line only', () async {
        firstGate.complete();
        await firstRing;
        redialGate.complete();
        await redialRing;
        datasource.closeCall(_room, endedAt: DateTime.now());
        await datasource.sendCallLine(_room);

        expect(
          client.sent.where((sent) => sent.type == callLineType),
          hasLength(2),
        );
      });

      test('the first ring failing late keeps the redial', () async {
        client.failure = Exception('M_FORBIDDEN');
        firstGate.complete();
        await expectLater(firstRing, throwsA(isA<Exception>()));
        client.failure = null;
        redialGate.complete();
        await redialRing;
        datasource.closeCall(_room, endedAt: DateTime.now());
        await datasource.sendCallLine(_room);

        expect(client.sent.map((sent) => sent.type), [
          'org.matrix.msc4075.rtc.notification',
          callLineType,
        ]);
      });
    });

    test(
      'an answer while the caller is still leaving does not count',
      () async {
        await datasource.sendRing(_videoJoin, membershipEventId: r'$member');
        datasource.closeCall(_room, endedAt: DateTime.now());
        client.room.states = _callMembers([_member(_alice)]);
        client.onSync.add(SyncUpdate(nextBatch: 'next'));
        await Future<void>.delayed(Duration.zero);

        await datasource.sendCallLine(_room);

        expect(client.sent.last.type, callLineType);
        expect(client.sent.last.content.containsKey('answered_ts'), isFalse);
      },
    );

    test('a call this device did not ring writes nothing', () async {
      datasource.closeCall(_room, endedAt: DateTime.now());
      await datasource.sendCallLine(_room);

      expect(client.sent, isEmpty);
    });
  });

  group('when the server refuses', () {
    final actions = <String, Future<void> Function(MatrixRtcDatasourceImpl)>{
      'a ring not sent is logged and reported to the caller': (datasource) =>
          datasource.sendRing(_videoJoin, membershipEventId: r'$member'),
      'push rules not set are logged and reported to the caller':
          (datasource) => datasource.ensureCallRingPushRules(),
    };

    actions.forEach((name, act) {
      test(name, () async {
        client
          ..room.dmUser = _alice.user
          ..rules = PushRuleSet(underride: [])
          ..failure = Exception('M_FORBIDDEN');
        Logs().outputEvents.clear();

        await expectLater(act(datasource), throwsA(isA<Exception>()));

        expect(
          Logs().outputEvents.where((event) => event.level == Level.warning),
          isNotEmpty,
        );
      });
    });
  });
}
