import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/shared_chats/datasources_impl/shared_chats_datasource_impl.dart';
import 'package:twake_chat/data/shared_chats/datasources_impl/shared_chats_datasource_impl.provider.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

import 'shared_chats_datasource_impl_test.mocks.dart';

const _me = '@me:example.org';
const _bob = '@bob:example.org';

typedef _LookupStep = ({Duration wait, int asked, bool sync});

typedef _FailingLookup = ({
  String name,
  Object Function() failure,
  double jitter,
  List<_LookupStep> steps,
});

class _FixedRandom implements Random {
  _FixedRandom(this.value);

  final double value;

  @override
  double nextDouble() => value;

  @override
  int nextInt(int max) => 0;

  @override
  bool nextBool() => false;
}

class _SpiedSyncs implements CachedStreamController<SyncUpdate> {
  final controller = StreamController<SyncUpdate>.broadcast();

  @override
  Stream<SyncUpdate> get stream => controller.stream;

  @override
  SyncUpdate? get value => null;

  @override
  Object? get lastError => null;

  @override
  bool get isClosed => controller.isClosed;

  @override
  void add(SyncUpdate value) => controller.add(value);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      controller.addError(error, stackTrace);

  @override
  Future close() => controller.close();
}

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<DatabaseApi>()])
void main() {
  late MockClient client;
  late MockDatabaseApi database;
  late CachedStreamController<SyncUpdate> onSync;
  late List<Room> rooms;
  var lookupsSeen = 0;

  setUp(() {
    client = MockClient();
    database = MockDatabaseApi();
    onSync = CachedStreamController<SyncUpdate>();
    rooms = [];
    lookupsSeen = 0;
    when(client.userID).thenReturn(_me);
    when(client.database).thenReturn(database);
    when(client.onSync).thenReturn(onSync);
    when(client.onRoomState).thenReturn(
      CachedStreamController<({String roomId, StrippedStateEvent state})>(),
    );
    when(client.rooms).thenAnswer((_) => rooms);
    when(client.accountData).thenReturn({});
    when(client.directChats).thenReturn({});
    when(client.roomPreviewLastEvents).thenReturn({});
    when(database.transaction(any)).thenAnswer(
      (invocation) =>
          (invocation.positionalArguments.single as Future<void> Function())(),
    );
  });

  void setMember(
    Room room,
    String membership, {
    String name = 'Bob',
    String userId = _bob,
  }) => room.setState(
    StrippedStateEvent(
      type: EventTypes.RoomMember,
      stateKey: userId,
      senderId: userId,
      content: {'membership': membership, 'displayname': name},
    ),
  );

  Room addRoom(
    String id, {
    Membership membership = Membership.join,
    String? bobIs = 'join',
    DateTime? messageAt,
  }) {
    final room = Room(
      id: id,
      client: client,
      membership: membership,
      summary: RoomSummary.fromJson({
        'm.joined_member_count': 3,
        'm.invited_member_count': 0,
      }),
    );
    room.partial = false;
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomName,
        stateKey: '',
        senderId: _me,
        content: {'name': 'Name of $id'},
      ),
    );
    if (bobIs != null) setMember(room, bobIs);
    room.lastEvent = Event(
      type: EventTypes.Message,
      content: {'msgtype': MessageTypes.Text, 'body': 'hi'},
      senderId: _bob,
      eventId: '\$$id',
      originServerTs: messageAt ?? DateTime(2026),
      room: room,
    );
    rooms.add(room);
    return room;
  }

  Stream<List<SharedChat>> watch([String userId = _bob, Random? random]) =>
      SharedChatsDatasourceImpl(
        client,
        random ?? _FixedRandom(0),
      ).watchRoomsWith(userId);

  void sendSync() => onSync.add(
    SyncUpdate(
      nextBatch: '1',
      rooms: RoomsUpdate(join: {'!lazy:t': JoinedRoomUpdate()}),
    ),
  );

  PostExpectation<Future<Map<String, Object?>>> lookupOfLazyRoom() =>
      when(client.getRoomStateWithKey('!lazy:t', EventTypes.RoomMember, _bob));

  int lookupsOfLazyRoom() => lookupsSeen += verify(
    client.getRoomStateWithKey('!lazy:t', EventTypes.RoomMember, _bob),
  ).callCount;

  MatrixException rateLimited({String? retryAfter, int? retryAfterMs}) =>
      MatrixException(
        http.Response(
          jsonEncode({
            'errcode': 'M_LIMIT_EXCEEDED',
            'error': 'slow down',
            'retry_after_ms': ?retryAfterMs,
          }),
          429,
          headers: {'retry-after': ?retryAfter},
        ),
      );

  MatrixException serverError(String errcode) =>
      MatrixException.fromJson({'errcode': errcode, 'error': errcode});

  List<String> ids(List<SharedChat> chats) => [
    for (final chat in chats) chat.roomId,
  ];

  test('reads the name, counts and activity of a shared room', () async {
    addRoom('!team:t', messageAt: DateTime(2026, 2, 3));

    final chat = (await watch().first).single;

    expect(chat.name, 'Name of !team:t');
    expect(chat.personName, 'Bob');
    expect(chat.memberCount, 3);
    expect(chat.hasMessage, isTrue);
    expect(chat.lastActivity, DateTime(2026, 2, 3));
  });

  test('marks a shared room without a name or an address', () async {
    void setState(Room room, String type, Map<String, Object?> content) =>
        room.setState(
          StrippedStateEvent(
            type: type,
            stateKey: '',
            senderId: _me,
            content: content,
          ),
        );
    addRoom('!named:t');
    final unnamed = addRoom('!unnamed:t');
    final addressed = addRoom('!addressed:t');
    for (final room in [unnamed, addressed]) {
      room.summary.mHeroes = [_bob];
      setState(room, EventTypes.RoomName, {'name': ''});
    }
    setState(addressed, EventTypes.RoomCanonicalAlias, {'alias': '#lunch:t'});

    final chats = await watch().first;

    expect(
      {for (final chat in chats) chat.name: chat.isNamed},
      {'Name of !named:t': true, 'Group with Bob': false, 'lunch': true},
    );
  });

  void storeStateEvent(Room room, String type) =>
      when(database.getEventList(room, limit: anyNamed('limit'))).thenAnswer(
        (_) async => [
          Event(
            type: type,
            content: {},
            senderId: _me,
            eventId: '\$state',
            stateKey: '',
            originServerTs: DateTime(2026),
            room: room,
          ),
        ],
      );

  test('marks a shared room without a message', () async {
    final room = addRoom('!quiet:t');
    room.lastEvent = null;
    storeStateEvent(room, EventTypes.RoomCreate);

    final chat = (await watch().first).single;

    expect(chat.hasMessage, isFalse);
  });

  test(
    'does not call a room silent when its history is not all here',
    () async {
      final partlyStored = addRoom('!partly stored:t')..lastEvent = null;
      storeStateEvent(partlyStored, EventTypes.RoomTopic);
      final unreadable = addRoom('!unreadable:t')..lastEvent = null;
      when(
        database.getEventList(unreadable, limit: anyNamed('limit')),
      ).thenThrow(Exception('database closed'));

      final chats = await watch().first;

      expect([for (final chat in chats) chat.hasMessage], [true, true]);
    },
  );

  test('leaves out direct, invited, left and unshared rooms', () async {
    addRoom('!shared:t');
    addRoom('!direct:t');
    addRoom('!invited:t', membership: Membership.invite);
    addRoom('!left:t', membership: Membership.leave);
    addRoom('!bobLeft:t', bobIs: 'leave');
    addRoom('!bobInvited:t', bobIs: 'invite');
    when(client.directChats).thenReturn({
      _bob: ['!direct:t'],
    });

    expect(ids(await watch().first), ['!shared:t']);
  });

  test('reads nothing for my own profile or a missing Matrix ID', () async {
    final room = addRoom('!shared:t');
    setMember(room, 'join', userId: _me);
    setMember(room, 'join', userId: 'bob@example.org');

    expect(await watch(_me).first, isEmpty);
    expect(await watch('bob@example.org').first, isEmpty);
  });

  test('adds a room once the server confirms the member', () async {
    addRoom('!known:t');
    addRoom('!lazy:t', bobIs: null);
    when(
      client.getRoomStateWithKey('!lazy:t', EventTypes.RoomMember, _bob),
    ).thenAnswer((_) async => {'membership': 'join', 'displayname': 'Bob'});

    final emissions = <List<String>>[];
    final subscription = watch().listen((chats) => emissions.add(ids(chats)));
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    onSync.add(
      SyncUpdate(
        nextBatch: '1',
        rooms: RoomsUpdate(join: {'!lazy:t': JoinedRoomUpdate()}),
      ),
    );
    await pumpEventQueue();

    expect(emissions, [
      ['!known:t'],
      ['!known:t', '!lazy:t'],
      ['!known:t', '!lazy:t'],
    ]);
    verify(
      client.getRoomStateWithKey('!lazy:t', EventTypes.RoomMember, _bob),
    ).called(1);
  });

  test('keeps a room hidden when the member lookup fails', () async {
    addRoom('!known:t');
    addRoom('!broken:t', bobIs: null);
    when(
      database.getUser(_bob, argThat(predicate<Room>((r) => !r.partial))),
    ).thenAnswer(
      (invocation) async =>
          (invocation.positionalArguments[1] as Room).id == '!broken:t'
          ? throw Exception('unreadable')
          : null,
    );

    expect(ids(await watch().first), ['!known:t']);
  });

  test('prefers the stored member of a room not fully loaded', () async {
    final room = addRoom('!partial:t')..partial = true;
    when(
      database.getUser(_bob, room),
    ).thenAnswer((_) async => User(_bob, room: room, membership: 'leave'));

    expect(await watch().first, isEmpty);
  });

  test('follows membership changes while watched', () async {
    final room = addRoom('!team:t');
    final emissions = <List<String>>[];
    final subscription = watch().listen((chats) => emissions.add(ids(chats)));
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    setMember(room, 'leave');
    onSync.add(
      SyncUpdate(
        nextBatch: '1',
        rooms: RoomsUpdate(join: {room.id: JoinedRoomUpdate()}),
      ),
    );
    await pumpEventQueue();

    expect(emissions, [
      ['!team:t'],
      <String>[],
    ]);
  });

  test('reads nothing without a client', () async {
    final chats = await SharedChatsDatasourceImpl(
      null,
      _FixedRandom(0),
    ).watchRoomsWith(_bob).first;

    expect(chats, isEmpty);
  });

  group('member lookup', () {
    setUp(() {
      addRoom('!known:t');
      addRoom('!lazy:t', bobIs: null);
    });

    Map<String, Object?> bobJoined([Object? name = 'Bob']) => {
      'membership': 'join',
      'displayname': name,
    };

    final subscriptions = <StreamSubscription<List<SharedChat>>>[];

    void scenario(void Function(FakeAsync async) body) => fakeAsync((async) {
      body(async);
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
      subscriptions.clear();
      async.flushMicrotasks();
    });

    List<List<String>> collect(FakeAsync async, [Random? random]) {
      final emissions = <List<String>>[];
      subscriptions.add(
        watch(_bob, random).listen((chats) => emissions.add(ids(chats))),
      );
      async.flushMicrotasks();
      return emissions;
    }

    test('never writes to the SDK database', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
        collect(async);

        verifyNever(database.storeEventUpdate(any, any, any, any));
      });
    });

    test('keeps a confirmed room when the local read fails later', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
        final emissions = collect(async);
        when(
          database.getUser(any, any),
        ).thenAnswer((_) async => throw Exception('unreadable'));

        sendSync();
        async.flushMicrotasks();

        expect(emissions.last, ['!known:t', '!lazy:t']);
      });
    });

    test('shows a room whose profile fields have the wrong type', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer(
          (_) async => {
            'membership': 'join',
            'displayname': 12,
            'avatar_url': true,
          },
        );

        expect(collect(async).last, ['!known:t', '!lazy:t']);
      });
    });

    test('hides a room whose membership has the wrong type', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer((_) async => {'membership': 7});

        expect(collect(async).last, ['!known:t']);
      });
    });

    test('goes on when the account data fails to load', () {
      scenario((async) {
        when(
          client.accountDataLoading,
        ).thenAnswer((_) => Future<void>.error(Exception('offline')));
        lookupOfLazyRoom().thenAnswer((_) async => bobJoined());

        expect(collect(async).last, ['!known:t', '!lazy:t']);
      });
    });

    _LookupStep after(Duration wait, {required int asked, bool sync = false}) =>
        (wait: wait, asked: asked, sync: sync);

    MatrixException tokenRejected({required bool softLogout}) =>
        MatrixException.fromJson({
          'errcode': 'M_UNKNOWN_TOKEN',
          'error': 'unknown',
          'soft_logout': softLogout,
        });

    final failingLookups = <_FailingLookup>[
      (
        name: 'asks again after a server error and then stops asking',
        failure: () => serverError('M_UNKNOWN'),
        jitter: 0,
        steps: [after(const Duration(minutes: 2), asked: 3)],
      ),
      for (final softLogout in [true, false])
        (
          name: 'stops asking on a rejected token with soft_logout $softLogout',
          failure: () => tokenRejected(softLogout: softLogout),
          jitter: 0,
          steps: [after(const Duration(minutes: 1), asked: 1, sync: true)],
        ),
      (
        name: 'waits for the first retry before asking again',
        failure: () => serverError('M_UNKNOWN'),
        jitter: 0,
        steps: [after(const Duration(milliseconds: 900), asked: 1, sync: true)],
      ),
      (
        name: 'waits for the Retry-After of a rate limit',
        failure: () => MatrixException.fromJson({
          'errcode': 'M_LIMIT_EXCEEDED',
          'error': 'slow down',
          'retry_after_ms': 20000,
        }),
        jitter: 0,
        steps: [
          after(const Duration(seconds: 19), asked: 1, sync: true),
          after(const Duration(seconds: 2), asked: 2),
        ],
      ),
      (
        name: 'waits for a very long retry_after_ms to the end',
        failure: () => MatrixException.fromJson({
          'errcode': 'M_LIMIT_EXCEEDED',
          'error': 'slow down',
          'retry_after_ms': 3600000,
        }),
        jitter: 0,
        steps: [
          after(const Duration(seconds: 3599), asked: 1),
          after(const Duration(seconds: 2), asked: 2),
        ],
      ),
      (
        name: 'reads retry_after_ms when Retry-After is not a number',
        failure: () => rateLimited(retryAfter: 'soon', retryAfterMs: 20000),
        jitter: 0,
        steps: [
          after(const Duration(seconds: 19), asked: 1, sync: true),
          after(const Duration(seconds: 2), asked: 2),
        ],
      ),
      (
        name: 'backs off when Retry-After is negative',
        failure: () => rateLimited(retryAfter: '-5'),
        jitter: 0,
        steps: [after(const Duration(seconds: 3), asked: 2)],
      ),
      (
        name: 'backs off when retry_after_ms is negative',
        failure: () => rateLimited(retryAfterMs: -1),
        jitter: 0,
        steps: [after(const Duration(seconds: 3), asked: 2)],
      ),
      (
        name: 'asks again after a network failure',
        failure: () => Exception('offline'),
        jitter: 0,
        steps: [after(const Duration(seconds: 3), asked: 2)],
      ),
      (
        name: 'does not ask again when the user is not in the room',
        failure: () => serverError('M_NOT_FOUND'),
        jitter: 0,
        steps: [after(const Duration(minutes: 1), asked: 1, sync: true)],
      ),
      (
        name: 'does not ask again when the server refuses the user',
        failure: () => serverError('M_FORBIDDEN'),
        jitter: 0,
        steps: [after(const Duration(minutes: 1), asked: 1, sync: true)],
      ),
      (
        name: 'stops asking when the server rejects the session',
        failure: () => serverError('M_UNKNOWN_TOKEN'),
        jitter: 0,
        steps: [after(const Duration(minutes: 1), asked: 1, sync: true)],
      ),
      (
        name: 'shortens the first retry by the jitter',
        failure: () => serverError('M_UNKNOWN'),
        jitter: 0.99,
        steps: [
          after(const Duration(milliseconds: 900), asked: 1),
          after(const Duration(milliseconds: 300), asked: 2),
        ],
      ),
      (
        name: 'spaces the first retry by 1 to 2 seconds',
        failure: () => serverError('M_UNKNOWN'),
        jitter: 0,
        steps: [
          after(const Duration(milliseconds: 900), asked: 1),
          after(const Duration(milliseconds: 1200), asked: 2),
        ],
      ),
      (
        name: 'doubles the wait of the second retry',
        failure: () => serverError('M_UNKNOWN'),
        jitter: 0,
        steps: [
          after(const Duration(milliseconds: 2900), asked: 2),
          after(const Duration(milliseconds: 2100), asked: 2),
          after(const Duration(milliseconds: 1100), asked: 3),
        ],
      ),
      (
        name: 'waits for the Retry-After header of a rate limit',
        failure: () => rateLimited(retryAfter: '7'),
        jitter: 0,
        steps: [
          after(const Duration(milliseconds: 6500), asked: 1),
          after(const Duration(seconds: 1), asked: 2),
        ],
      ),
      (
        name: 'waits for a very long Retry-After to the end',
        failure: () => rateLimited(retryAfter: '3600'),
        jitter: 0,
        steps: [
          after(const Duration(seconds: 3599), asked: 1),
          after(const Duration(seconds: 2), asked: 2),
        ],
      ),
    ];

    for (final lookup in failingLookups) {
      test(lookup.name, () {
        scenario((async) {
          var asked = 0;
          lookupOfLazyRoom().thenAnswer((_) async {
            asked++;
            throw lookup.failure();
          });
          final emissions = collect(async, _FixedRandom(lookup.jitter));
          for (final step in lookup.steps) {
            async.elapse(step.wait);
            if (step.sync) sendSync();
            async.flushMicrotasks();
            expect(asked, step.asked);
          }
          expect(emissions.last, ['!known:t']);
        });
      });
    }

    test('gives up on a lookup that hangs and asks again later', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer(
          (_) => Completer<Map<String, Object?>>().future,
        );
        final emissions = collect(async);
        async.elapse(const Duration(seconds: 9));
        expect(lookupsOfLazyRoom(), 1);

        async.elapse(const Duration(seconds: 6));

        expect(lookupsOfLazyRoom(), 2);
        expect(emissions.last, ['!known:t']);
      });
    });

    test('shows the room once a retry succeeds', () {
      scenario((async) {
        var failures = 1;
        lookupOfLazyRoom().thenAnswer(
          (_) async =>
              failures-- > 0 ? throw serverError('M_UNKNOWN') : bobJoined(),
        );
        final emissions = collect(async);
        async.elapse(const Duration(seconds: 3));

        expect(emissions.first, ['!known:t']);
        expect(emissions.last, ['!known:t', '!lazy:t']);
      });
    });

    test(
      'leaves no retry timer behind when a lookup fails after the cancel',
      () {
        scenario((async) {
          final answer = Completer<Map<String, Object?>>();
          lookupOfLazyRoom().thenAnswer((_) => answer.future);
          collect(async);
          for (final subscription in subscriptions) {
            unawaited(subscription.cancel());
          }
          subscriptions.clear();
          async.flushMicrotasks();

          answer.completeError(serverError('M_UNKNOWN'));
          async.flushMicrotasks();

          expect(async.nonPeriodicTimerCount, 0);
        });
      },
    );

    test('sends no more lookups once cancelled', () async {
      for (var i = 0; i < 9; i++) {
        addRoom('!more$i:t', bobIs: null);
      }
      final answer = Completer<Map<String, Object?>>();
      when(
        client.getRoomStateWithKey(any, EventTypes.RoomMember, _bob),
      ).thenAnswer((_) => answer.future);
      final subscription = watch().listen((_) {});
      await pumpEventQueue();
      final sentBeforeCancel = verify(
        client.getRoomStateWithKey(any, EventTypes.RoomMember, _bob),
      ).callCount;

      unawaited(subscription.cancel());
      answer.complete(bobJoined());
      await pumpEventQueue();

      expect(sentBeforeCancel, 8);
      verifyNever(client.getRoomStateWithKey(any, EventTypes.RoomMember, _bob));
    });

    test('reads again after a sync that arrives during a lookup', () async {
      final answer = Completer<Map<String, Object?>>();
      lookupOfLazyRoom().thenAnswer((_) => answer.future);
      final emissions = <List<String>>[];
      final subscription = watch().listen((chats) => emissions.add(ids(chats)));
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      sendSync();
      await pumpEventQueue();
      final before = emissions.length;
      answer.complete(bobJoined());
      await pumpEventQueue();

      expect(emissions.length, greaterThan(before));
      expect(emissions.last, ['!known:t', '!lazy:t']);
      expect(lookupsOfLazyRoom(), 1);
    });

    test('keeps a confirmed room while the server refuses to answer again', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
        final emissions = collect(async);
        lookupOfLazyRoom().thenAnswer(
          (_) async => throw rateLimited(retryAfterMs: 3600000),
        );

        async.elapse(const Duration(minutes: 30));

        expect(lookupsOfLazyRoom(), 2);
        expect(emissions.skip(1), everyElement(['!known:t', '!lazy:t']));
      });
    });

    final departures = <String, Future<Map<String, Object?>> Function()>{
      'has left': () async => {'membership': 'leave'},
      'is unknown': () async => throw serverError('M_NOT_FOUND'),
    };
    for (final MapEntry(key: name, value: answer) in departures.entries) {
      test('drops a confirmed room once the server says the user $name', () {
        scenario((async) {
          lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
          final emissions = collect(async);
          expect(emissions.last, ['!known:t', '!lazy:t']);
          lookupOfLazyRoom().thenAnswer((_) => answer());

          async.elapse(const Duration(minutes: 11));

          expect(emissions.last, ['!known:t']);
        });
      });
    }

    void completeLazyRoom() =>
        rooms
            .firstWhere((room) => room.id == '!lazy:t')
            .summary = RoomSummary.fromJson({
          'm.joined_member_count': 0,
          'm.invited_member_count': 0,
        });

    test('keeps a confirmed room when reading a complete list fails', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
        final emissions = collect(async);
        when(
          database.getUser(any, any),
        ).thenAnswer((_) async => throw Exception('unreadable'));

        completeLazyRoom();
        sendSync();
        async.flushMicrotasks();

        expect(emissions.last, ['!known:t', '!lazy:t']);
      });
    });

    final departuresWhileWaiting = <String, void Function(Room room)>{
      'in memory': (room) => setMember(room, 'leave'),
      'by ban': (room) => setMember(room, 'ban'),
      'and invited again': (room) => setMember(room, 'invite'),
      'in the database only': (room) {
        room.partial = true;
        when(
          database.getUser(_bob, room),
        ).thenAnswer((_) async => User(_bob, room: room, membership: 'leave'));
      },
    };
    for (final MapEntry(key: name, value: depart)
        in departuresWhileWaiting.entries) {
      test('drops a room departed $name while another lookup is pending', () {
        scenario((async) {
          final pending = Completer<Map<String, Object?>>();
          addRoom('!slow:t', bobIs: null);
          lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
          when(
            client.getRoomStateWithKey('!slow:t', EventTypes.RoomMember, _bob),
          ).thenAnswer((_) => pending.future);
          final emissions = collect(async);

          depart(rooms.firstWhere((room) => room.id == '!lazy:t'));
          pending.complete(bobJoined());
          async.flushMicrotasks();

          expect(emissions, [
            ['!known:t'],
            ['!known:t', '!slow:t'],
          ]);
        });
      });
    }

    test('drops a stored room departed while a lookup is pending', () {
      scenario((async) {
        final pending = Completer<Map<String, Object?>>();
        lookupOfLazyRoom().thenAnswer((_) => pending.future);
        final emissions = collect(async);

        setMember(rooms.firstWhere((room) => room.id == '!known:t'), 'leave');
        pending.complete(bobJoined());
        async.flushMicrotasks();

        expect(emissions, [
          ['!known:t'],
          ['!lazy:t'],
        ]);
      });
    });

    test('drops a room left in memory when the local read fails', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
        final emissions = collect(async);
        expect(emissions.last, ['!known:t', '!lazy:t']);
        when(
          database.getUser(any, any),
        ).thenAnswer((_) async => throw Exception('unreadable'));

        final lazy = rooms.firstWhere((room) => room.id == '!lazy:t')
          ..partial = true;
        setMember(lazy, 'leave');
        sendSync();
        async.flushMicrotasks();

        expect(emissions.last, ['!known:t']);
      });
    });

    test('ignores an answer older than a departure synced meanwhile', () {
      scenario((async) {
        final answer = Completer<Map<String, Object?>>();
        lookupOfLazyRoom().thenAnswer((_) => answer.future);
        final emissions = collect(async);

        setMember(rooms.firstWhere((room) => room.id == '!lazy:t'), 'leave');
        sendSync();
        answer.complete(bobJoined());
        async.flushMicrotasks();

        expect(emissions, everyElement(['!known:t']));
      });
    });

    test('drops a confirmed room once the complete member list lacks them', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
        final emissions = collect(async);
        expect(emissions.last, ['!known:t', '!lazy:t']);

        completeLazyRoom();
        sendSync();
        async.flushMicrotasks();

        expect(emissions.last, ['!known:t']);
      });
    });

    test('drops a confirmed room once the room state says the user left', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
        final emissions = collect(async);
        expect(emissions.last, ['!known:t', '!lazy:t']);

        final lazy = rooms.firstWhere((room) => room.id == '!lazy:t');
        setMember(lazy, 'leave');
        sendSync();
        async.flushMicrotasks();

        expect(emissions.last, ['!known:t']);
      });
    });

    test('ignores a sync without account data or room changes', () {
      scenario((async) {
        lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
        final emissions = collect(async);
        final lazy = rooms.firstWhere((room) => room.id == '!lazy:t');
        setMember(lazy, 'leave');

        onSync.add(SyncUpdate(nextBatch: '2'));
        async.elapse(const Duration(seconds: 5));
        expect(emissions.last, ['!known:t', '!lazy:t']);

        sendSync();
        async.elapse(const Duration(seconds: 5));
        expect(emissions.last, ['!known:t']);
      });
    });

    final syncsThatChangeRooms = {
      'account data': SyncUpdate(
        nextBatch: '2',
        accountData: [BasicEvent(type: 'm.direct', content: {})],
      ),
      'a left room': SyncUpdate(
        nextBatch: '2',
        rooms: RoomsUpdate(leave: {'!gone:t': LeftRoomUpdate()}),
      ),
    };
    for (final sync in syncsThatChangeRooms.entries) {
      test('reads again after a sync with ${sync.key}', () {
        scenario((async) {
          lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
          final emissions = collect(async);
          final lazy = rooms.firstWhere((room) => room.id == '!lazy:t');
          setMember(lazy, 'leave');

          onSync.add(sync.value);
          async.elapse(const Duration(seconds: 5));

          expect(emissions.last, ['!known:t']);
        });
      });
    }

    test('stops listening to syncs once cancelled', () async {
      final syncs = _SpiedSyncs();
      when(client.onSync).thenReturn(syncs);
      lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
      final subscription = watch().listen((_) {});
      await pumpEventQueue();
      expect(syncs.controller.hasListener, isTrue);

      await subscription.cancel();
      await pumpEventQueue();

      expect(syncs.controller.hasListener, isFalse);
    });

    void addLazyRooms(int count) {
      for (var i = 0; i < count; i++) {
        addRoom('!more$i:t', bobIs: null);
      }
    }

    PostExpectation<Future<Map<String, Object?>>> anyLookup() =>
        when(client.getRoomStateWithKey(any, EventTypes.RoomMember, _bob));

    int lookupsSent() => verify(
      client.getRoomStateWithKey(any, EventTypes.RoomMember, _bob),
    ).callCount;

    test('sends no lookup of a later batch once the session is rejected', () {
      scenario((async) {
        addLazyRooms(9);
        anyLookup().thenAnswer(
          (_) async => throw serverError('M_UNKNOWN_TOKEN'),
        );
        collect(async);
        async.elapse(const Duration(minutes: 1));

        expect(lookupsSent(), 8);
      });
    });

    test('holds the next batch until a rate limit ends', () {
      scenario((async) {
        addLazyRooms(9);
        anyLookup().thenAnswer(
          (_) async => throw rateLimited(retryAfter: '20'),
        );
        collect(async);
        expect(lookupsSent(), 8);

        async.elapse(const Duration(seconds: 19));
        sendSync();
        async.flushMicrotasks();
        verifyNever(
          client.getRoomStateWithKey(any, EventTypes.RoomMember, _bob),
        );

        async.elapse(const Duration(seconds: 2));
        expect(lookupsSent(), 8);
      });
    });

    test('logs a failed lookup without the room or user ID', () {
      scenario((async) {
        final logged = Logs().outputEvents.length;
        lookupOfLazyRoom().thenAnswer(
          (_) async => throw http.ClientException(
            'Connection closed for !lazy:t and $_bob',
            Uri.parse(
              'https://example.org/_matrix/client/v3/rooms/!lazy:t/state/m.room.member/$_bob',
            ),
          ),
        );
        collect(async);

        final lines = [
          for (final event in Logs().outputEvents.skip(logged))
            '${event.title} ${event.exception}',
        ];
        expect(lines, isNotEmpty);
        expect(lines.where((line) => line.contains('!lazy')), isEmpty);
        expect(lines.where((line) => line.contains('@bob')), isEmpty);
      });
    });

    test('reads once more, not once per sync, after a long lookup', () {
      scenario((async) {
        final answer = Completer<Map<String, Object?>>();
        lookupOfLazyRoom().thenAnswer((_) => answer.future);
        final emissions = collect(async);
        for (var i = 0; i < 3; i++) {
          sendSync();
          async.elapse(const Duration(seconds: 2));
        }
        final before = emissions.length;

        answer.complete(bobJoined());
        async.flushMicrotasks();

        expect(emissions.length - before, 2);
        expect(emissions.last, ['!known:t', '!lazy:t']);
      });
    });

    test('lets an Error of a lookup through', () async {
      lookupOfLazyRoom().thenAnswer((_) async => throw StateError('bug'));

      await expectLater(watch(), emitsThrough(emitsError(isStateError)));
    });

    final hangingLoads = {
      'rooms': () => client.roomsLoading,
      'account data': () => client.accountDataLoading,
    };
    for (final load in hangingLoads.entries) {
      test('goes on when the ${load.key} never finish loading', () {
        scenario((async) {
          when(load.value()).thenAnswer((_) => Completer<void>().future);
          lookupOfLazyRoom().thenAnswer((_) async => bobJoined());
          final emissions = collect(async);
          expect(emissions, isEmpty);

          async.elapse(const Duration(seconds: 11));

          expect(emissions.last, ['!known:t', '!lazy:t']);
        });
      });
    }
  });

  group('sharedChatsSourceProvider', () {
    Future<List<String>> chatsThroughProvider(Client? active) {
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [activeMatrixClientProvider.overrideWithValue(active)],
      );
      return container
          .read(sharedChatsSourceProvider)
          .watchRoomsWith(_bob)
          .first
          .then(ids);
    }

    test('reads the rooms of the active client', () async {
      addRoom('!shared:t');

      expect(await chatsThroughProvider(client), ['!shared:t']);
    });

    test('reads nothing when no account is active', () async {
      addRoom('!shared:t');

      expect(await chatsThroughProvider(null), isEmpty);
    });
  });
}
