import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/archived_rooms/datasources/archived_rooms_datasource.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_keeper.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';

import '../../../fixtures/fake_archive_client.dart';

SyncUpdate _left(String roomId, MatrixEvent event) => SyncUpdate(
  nextBatch: 'n',
  rooms: RoomsUpdate(
    leave: {
      roomId: LeftRoomUpdate(timeline: TimelineUpdate(events: [event])),
    },
  ),
);

class _RejoinRefused implements ArchivedRoomsDatasource {
  _RejoinRefused(this._inner);

  final ArchivedRoomsDatasource _inner;
  int refusals = 0;

  @override
  Future<void> addRecord(ArchiveEntry entry) => _inner.addRecord(entry);

  @override
  Future<void> dropForgotten(String roomId) => _inner.dropForgotten(roomId);

  @override
  Future<void> removeLocalRoom(String roomId) => _inner.removeLocalRoom(roomId);

  @override
  Future<void> markRejoined(Iterable<String> roomIds) async {
    refusals++;
    throw ArchivedRoomActionFailedException(cause: Exception('refused'));
  }
}

class _Harness {
  late FakeArchiveClient client;
  late ArchivedRoomsKeeper keeper;

  void prepare() {
    client = FakeArchiveClient();
    final sessions = ArchivedRoomsSessions();
    keeper = ArchivedRoomsKeeper(
      (client) => ArchivedRoomsDatasourceImpl(client, sessions),
      now: () => DateTime.fromMillisecondsSinceEpoch(77),
    );
    addTearDown(keeper.dispose);
  }

  List<Map<Object?, Object?>> records() => recordsOf(client);

  List<Map<Object?, Object?>> recordsOf(FakeArchiveClient account) => [
    for (final room in (account.serverContent?['rooms'] as List?) ?? const [])
      room as Map<Object?, Object?>,
  ];

  Future<FakeArchiveRoom> watched(
    String id, {
    Membership membership = Membership.join,
  }) async {
    final room = FakeArchiveRoom(id, client, membership: membership);
    client.rooms.add(room);
    keeper.watch([client]);
    await pumpEventQueue();
    return room;
  }

  Future<void> aSyncedDepartureFromAJoinedRoom() async {
    final room = await watched('!a');
    room.membership = Membership.leave;

    client.onSync.add(_left('!a', memberEvent('leave', at: 55)));
    await pumpEventQueue();

    expect(records().single['roomId'], '!a');
    expect(records().single['name'], 'Team');
    expect(records().single['leftAt'], 55);
    expect(records().single, isNot(contains('ban')));
  }

  Future<void> aBanIsRecordedWithWhoBanned() async {
    final room = await watched('!a');
    room.membership = Membership.leave;

    client.onSync.add(
      _left(
        '!a',
        memberEvent('ban', sender: '@bob:example.org', reason: 'spam'),
      ),
    );
    await pumpEventQueue();

    expect(records().single['ban'], {'by': 'Bob', 'reason': 'spam'});
  }

  Future<void> aRejectedInvitationIsNotRecorded() async {
    await watched('!a', membership: Membership.invite);

    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();

    expect(client.serverContent, isNull);
  }

  Future<void> anAccountThatIsGoneIsNo() async {
    final room = await watched('!a');
    await keeper.watch(const []);
    room.membership = Membership.leave;

    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();

    expect(client.serverContent, isNull);
  }

  Future<void> aRoomThatCannotBeDescribedDoes() async {
    final broken = FakeArchiveRoom('!a', client)..nameError = Exception('name');
    client.rooms.add(broken);
    final other = await watched('!b');
    broken.membership = Membership.leave;
    other.membership = Membership.leave;

    client.onSync.add(
      SyncUpdate(
        nextBatch: 'n',
        rooms: RoomsUpdate(
          leave: {
            for (final roomId in ['!a', '!b'])
              roomId: LeftRoomUpdate(
                timeline: TimelineUpdate(events: [memberEvent('leave')]),
              ),
          },
        ),
      ),
    );
    await pumpEventQueue();

    expect(records().single['roomId'], '!b');
  }

  Future<void> aDepartureThatCannotBeSavedDoes() async {
    final first = await watched('!a');
    final second = await watched('!b');
    client.writeError = matrixError('M_LIMIT_EXCEEDED');
    first.membership = Membership.leave;
    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();

    client.writeError = null;
    second.membership = Membership.leave;
    client.onSync.add(_left('!b', memberEvent('leave')));
    await pumpEventQueue();

    expect(records().single['roomId'], '!b');
  }

  Future<void> aForgottenRoomLosesItsRecord() async {
    final room = await watched('!a');
    await room.leave();
    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();

    await keeper.forgetAndDrop(room);
    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();

    expect(room.calls, ['leave', 'forget']);
    expect(records(), isEmpty);
  }

  Future<void> aRoomForgottenBeforeItsDepartureSyncs() async {
    final room = await watched('!a');

    await keeper.dropForgotten(client, '!a');
    client.onSync.add(SyncUpdate(nextBatch: 'n'));
    await pumpEventQueue();
    room.membership = Membership.leave;
    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();

    expect(records(), isEmpty);
  }

  Future<void> aForgottenRoomJoinedAgainIsRecorded() async {
    final room = await watched('!a', membership: Membership.leave);
    await keeper.dropForgotten(client, '!a');

    room.membership = Membership.join;
    client.onSync.add(SyncUpdate(nextBatch: 'n'));
    await pumpEventQueue();
    room.membership = Membership.leave;
    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();

    expect(records().single['roomId'], '!a');
  }

  Future<void> aRoomRejoinedAfterAQueuedForget() async {
    final other = FakeArchiveRoom('!b', client);
    client.rooms.add(other);
    final room = await watched('!a');
    final gate = Completer<void>();
    client.writeGate = gate.future;
    other.membership = Membership.leave;
    client.onSync.add(_left('!b', memberEvent('leave')));
    await pumpEventQueue();

    room.membership = Membership.leave;
    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();
    final forget = keeper.dropForgotten(client, '!a');
    room.membership = Membership.join;
    client.onSync.add(SyncUpdate(nextBatch: 'n'));
    await pumpEventQueue();
    room.membership = Membership.leave;
    client.onSync.add(_left('!a', memberEvent('leave', at: 2000)));
    gate.complete();
    await forget;
    await pumpEventQueue();

    expect(records().map((record) => record['roomId']), ['!a', '!b']);
  }

  Future<void> aDepartureSyncedAfterAQueuedForget() async {
    final other = FakeArchiveRoom('!b', client);
    client.rooms.add(other);
    final room = await watched('!a');
    final gate = Completer<void>();
    client.writeGate = gate.future;
    other.membership = Membership.leave;
    client.onSync.add(_left('!b', memberEvent('leave')));
    await pumpEventQueue();

    final forget = keeper.dropForgotten(client, '!a');
    room.membership = Membership.leave;
    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();
    gate.complete();
    await forget;
    await pumpEventQueue();

    expect(records().single['roomId'], '!b');
  }

  Future<void> aRecordThatCannotBeRemovedDoes() async {
    final room = await watched('!a', membership: Membership.leave);
    client.serverContent = {
      'rooms': [
        {'roomId': '!a'},
      ],
    };
    client.writeError = matrixError('M_LIMIT_EXCEEDED');

    await keeper.forgetAndDrop(room);

    expect(room.calls, ['forget']);
    expect(client.writeAttempts, 1);
    expect(records().single['roomId'], '!a');
  }

  Future<void> aDepartureIsRecordedInItsOwnAccountOnly() async {
    final other = FakeArchiveClient();
    final room = FakeArchiveRoom('!a', client);
    final otherRoom = FakeArchiveRoom('!b', other);
    client.rooms.add(room);
    other.rooms.add(otherRoom);
    keeper.watch([other, client]);
    await pumpEventQueue();

    room.membership = Membership.leave;
    client.onSync.add(_left('!a', memberEvent('leave')));
    otherRoom.membership = Membership.leave;
    other.onSync.add(_left('!b', memberEvent('leave')));
    await pumpEventQueue();

    expect(records().single['roomId'], '!a');
    expect(recordsOf(other).single['roomId'], '!b');
  }

  Future<void> aForgetRefusedByTheServerKeeps() async {
    final room = await watched('!a', membership: Membership.leave);
    client.serverContent = {
      'rooms': [
        {'roomId': '!a'},
      ],
    };
    room.forgetError = matrixError('M_UNKNOWN');

    await expectLater(
      keeper.forgetAndDrop(room),
      throwsA(isA<MatrixException>()),
    );
    expect(records().single['roomId'], '!a');
  }

  Future<void> anAccountRemovedWhileItLoads() async {
    final loading = Completer<void>();
    client.loading = loading.future;
    final room = FakeArchiveRoom('!a', client);
    client.rooms.add(room);

    unawaited(keeper.watch([client]));
    await keeper.watch(const []);
    loading.complete();
    await pumpEventQueue();
    room.membership = Membership.leave;
    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();

    expect(client.serverContent, isNull);
  }

  Future<void> aRecordRemovedByAnotherClientDrops() async {
    client.accountData = {
      'app.twake.chat.archived_rooms': BasicEvent(
        type: 'app.twake.chat.archived_rooms',
        content: {
          'rooms': [
            {'roomId': '!a'},
          ],
        },
      ),
    };
    await watched('!a', membership: Membership.leave);

    client.accountData = {
      'app.twake.chat.archived_rooms': BasicEvent(
        type: 'app.twake.chat.archived_rooms',
        content: {'rooms': <Object?>[]},
      ),
    };
    client.onSync.add(
      SyncUpdate(
        nextBatch: 'n',
        accountData: [client.accountData.values.single],
      ),
    );
    await pumpEventQueue();

    expect(client.database.forgotten, ['!a']);
    expect(client.rooms, isEmpty);
    expect(client.calls, isEmpty);
  }

  Future<void> aRecordDroppedByThe200Cap() async {
    BasicEvent content(Iterable<String> ids) => BasicEvent(
      type: 'app.twake.chat.archived_rooms',
      content: {
        'rooms': [
          for (final id in ids) {'roomId': id},
        ],
      },
    );
    client.accountData = {
      'app.twake.chat.archived_rooms': content(['!a']),
    };
    await watched('!a', membership: Membership.leave);

    final full = content([for (var i = 0; i < 200; i++) '!$i']);
    client.accountData = {'app.twake.chat.archived_rooms': full};
    client.onSync.add(SyncUpdate(nextBatch: 'n', accountData: [full]));
    await pumpEventQueue();

    expect(client.database.forgotten, isEmpty);
    expect(client.rooms, hasLength(1));
  }

  Future<void> anAccountRemovedWhileLocalRooms() async {
    BasicEvent content(Iterable<String> ids) => BasicEvent(
      type: 'app.twake.chat.archived_rooms',
      content: {
        'rooms': [
          for (final id in ids) {'roomId': id},
        ],
      },
    );
    client.accountData = {
      'app.twake.chat.archived_rooms': content(['!a', '!b']),
    };
    client.rooms.add(
      FakeArchiveRoom('!b', client, membership: Membership.leave),
    );
    await watched('!a', membership: Membership.leave);
    final dropping = Completer<void>();
    client.database.gate = dropping.future;

    final empty = content(const []);
    client.accountData = {'app.twake.chat.archived_rooms': empty};
    client.onSync.add(SyncUpdate(nextBatch: 'n', accountData: [empty]));
    await pumpEventQueue();
    await keeper.watch(const []);
    dropping.complete();
    await pumpEventQueue();

    expect(client.database.forgotten, hasLength(1));
  }

  void departureTests() {
    test(
      'a synced departure from a joined room is recorded',
      aSyncedDepartureFromAJoinedRoom,
    );
    test(
      'a departure is recorded in its own account only',
      aDepartureIsRecordedInItsOwnAccountOnly,
    );
    test(
      'a ban is recorded with who banned and why',
      aBanIsRecordedWithWhoBanned,
    );
    test(
      'a rejected invitation is not recorded',
      aRejectedInvitationIsNotRecorded,
    );
    test(
      'an account that is gone is no longer watched',
      anAccountThatIsGoneIsNo,
    );
    test(
      'a room that cannot be described does not stop the others',
      aRoomThatCannotBeDescribedDoes,
    );
    test(
      'a departure that cannot be saved does not stop the next one',
      aDepartureThatCannotBeSavedDoes,
    );
    test(
      'an account removed while it loads is never watched',
      anAccountRemovedWhileItLoads,
    );
  }

  Future<void> aRejoinThatCannotBeMarkedIsLeftAlone() async {
    final refusing = _RejoinRefused(
      ArchivedRoomsDatasourceImpl(client, ArchivedRoomsSessions()),
    );
    keeper = ArchivedRoomsKeeper((_) => refusing);
    addTearDown(keeper.dispose);
    final room = await watched('!a', membership: Membership.leave);
    room.membership = Membership.join;
    client.onSync.add(SyncUpdate(nextBatch: 'n'));
    await pumpEventQueue();

    room.membership = Membership.leave;
    client.onSync.add(_left('!a', memberEvent('leave')));
    await pumpEventQueue();

    expect(refusing.refusals, 1);
    expect(records().single['roomId'], '!a');
  }

  void forgetTests() {
    test(
      'a forgotten room loses its record and is not recorded again',
      aForgottenRoomLosesItsRecord,
    );
    test(
      'a room forgotten before its departure syncs is never recorded',
      aRoomForgottenBeforeItsDepartureSyncs,
    );
    test(
      'a forgotten room joined again is recorded when left again',
      aForgottenRoomJoinedAgainIsRecorded,
    );
    test(
      'a room rejoined after a queued forget is recorded when left again',
      aRoomRejoinedAfterAQueuedForget,
    );
    test(
      'a departure synced after a queued forget is not recorded',
      aDepartureSyncedAfterAQueuedForget,
    );
    test(
      'a record that cannot be removed does not fail the forget',
      aRecordThatCannotBeRemovedDoes,
    );
    test(
      'a forget refused by the server keeps the record and fails',
      aForgetRefusedByTheServerKeeps,
    );
    test(
      'a rejoin that cannot be marked does not stop the watch',
      aRejoinThatCannotBeMarkedIsLeftAlone,
    );
  }

  void localCopyTests() {
    test(
      'a record removed by another client drops the local room',
      aRecordRemovedByAnotherClientDrops,
    );
    test(
      'a record dropped by the 200 cap keeps the local history',
      aRecordDroppedByThe200Cap,
    );
    test(
      'an account removed while local rooms are dropped stops dropping',
      anAccountRemovedWhileLocalRooms,
    );
  }
}

void main() {
  final harness = _Harness();
  setUp(harness.prepare);
  group('departures', harness.departureTests);
  group('forgets', harness.forgetTests);
  group('local copies', harness.localCopyTests);
}
