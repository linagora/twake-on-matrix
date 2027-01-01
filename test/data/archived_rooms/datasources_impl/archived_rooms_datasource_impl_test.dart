import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';

import '../../../fixtures/fake_archive_client.dart';
import '../../../fixtures/fake_retry_time.dart';

class _Harness {
  late FakeArchiveClient client;
  late ArchivedRoomsSessions sessions;
  late ArchivedRoomsDatasourceImpl datasource;

  void prepare() {
    client = FakeArchiveClient();
    sessions = ArchivedRoomsSessions();
    datasource = ArchivedRoomsDatasourceImpl(
      client,
      sessions,
      FakeRetryTime().retry,
    );
  }

  List<Object?> serverIds() => [
    for (final room in client.serverContent!['rooms'] as List)
      (room as Map)['roomId'],
  ];

  Future<void> concurrentRecordsAreAllKept() async {
    await Future.wait([
      datasource.addRecord(const ArchiveEntry(roomId: '!a')),
      datasource.addRecord(const ArchiveEntry(roomId: '!b')),
    ]);

    expect(serverIds(), ['!b', '!a']);
  }

  Future<void> forgettingARoomThatHasNoRecord() async {
    client.serverContent = {
      'rooms': [
        {'roomId': '!b'},
      ],
    };
    client.writeError = matrixError('M_UNKNOWN');

    await datasource.dropForgotten('!a');

    expect(serverIds(), ['!b']);
  }

  Future<void> aForgottenRoomLosesItsRecord() async {
    client.serverContent = {
      'rooms': [
        {'roomId': '!a'},
        {'roomId': '!b'},
      ],
    };

    await datasource.dropForgotten('!a');

    expect(serverIds(), ['!b']);
    expect(sessions.of(client).isForgotten('!a'), isTrue);
  }

  Future<void> aForgottenRoomWhoseRecordCannot() async {
    client.serverContent = {
      'rooms': [
        {'roomId': '!a'},
      ],
    };
    client.writeError = matrixError('M_UNKNOWN');

    await expectLater(
      datasource.dropForgotten('!a'),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );
    expect(serverIds(), ['!a']);
    expect(sessions.of(client).isForgotten('!a'), isTrue);
  }

  Future<void> aRoomForgottenInOneAccount() async {
    final other = FakeArchiveClient();
    final otherDatasource = ArchivedRoomsDatasourceImpl(
      other,
      sessions,
      FakeRetryTime().retry,
    );
    final otherGate = Completer<void>();
    other.writeGate = otherGate.future;

    await datasource.dropForgotten('!a');
    final otherRecord = otherDatasource.addRecord(
      const ArchiveEntry(roomId: '!a'),
    );
    await datasource.addRecord(const ArchiveEntry(roomId: '!b'));
    otherGate.complete();
    await otherRecord;

    expect(serverIds(), ['!b']);
    expect(other.serverContent?['rooms'], [containsPair('roomId', '!a')]);
  }

  Completer<void> holdQueue() {
    final gate = Completer<void>();
    client.writeGate = gate.future;
    unawaited(datasource.addRecord(const ArchiveEntry(roomId: '!b')));
    return gate;
  }

  Future<void> aJoinQueuedAfterAForgetClears() async {
    final gate = holdQueue();

    final forget = datasource.dropForgotten('!a');
    final join = datasource.markRejoined(['!a']);
    gate.complete();
    await Future.wait([forget, join]);

    expect(sessions.of(client).isForgotten('!a'), isFalse);
  }

  Future<void> aForgetQueuedAfterAJoinKeeps() async {
    sessions.of(client).markForgotten('!a');
    final gate = holdQueue();

    final join = datasource.markRejoined(['!a']);
    final forget = datasource.dropForgotten('!a');
    gate.complete();
    await Future.wait([join, forget]);

    expect(sessions.of(client).isForgotten('!a'), isTrue);
  }

  Future<void> aDepartureQueuedAfterAForget() async {
    final gate = holdQueue();

    final forget = datasource.dropForgotten('!a');
    final departure = datasource.addRecord(const ArchiveEntry(roomId: '!a'));
    gate.complete();
    await Future.wait([forget, departure]);

    expect(serverIds(), ['!b']);
  }

  Future<void> aJoinOfForgottenRoomsLetsOnly() async {
    sessions.of(client).markForgotten('!a');
    sessions.of(client).markForgotten('!c');
    final gate = holdQueue();

    final before = datasource.addRecord(const ArchiveEntry(roomId: '!a'));
    final join = datasource.markRejoined(['!a', '!c']);
    final after = datasource.addRecord(const ArchiveEntry(roomId: '!c'));
    gate.complete();
    await Future.wait([before, join, after]);

    expect(serverIds(), ['!c', '!b']);
  }

  Future<void> aRecordThatCannotBeWritten() async {
    client.writeError = matrixError('M_UNKNOWN');

    await expectLater(
      datasource.addRecord(const ArchiveEntry(roomId: '!a')),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );
  }

  Future<void> aProgrammerErrorInAWrite() async {
    client.writeError = StateError('bug');

    await expectLater(
      datasource.addRecord(const ArchiveEntry(roomId: '!a')),
      throwsStateError,
    );
  }

  Future<void> aRecordWrittenAfterALogout() async {
    client.userID = null;

    await expectLater(
      datasource.addRecord(const ArchiveEntry(roomId: '!a')),
      throwsA(isA<ArchivedRoomsNoAccountException>()),
    );
  }

  Future<void> anUnreadableArchiveStopsTheWrite() async {
    client.readError = matrixError('M_UNKNOWN');

    await expectLater(
      datasource.addRecord(const ArchiveEntry(roomId: '!a')),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );
    expect(client.serverContent, isNull);
  }

  void registerWriteFailures() {
    for (final (cause, error) in [
      ('rate limit', matrixError(MatrixError.M_LIMIT_EXCEEDED.name)),
      (
        'soft logout',
        MatrixException.fromJson({
          'errcode': MatrixError.M_UNKNOWN_TOKEN.name,
          'soft_logout': true,
        }),
      ),
      ('revoked token', matrixError(MatrixError.M_UNKNOWN_TOKEN.name)),
      ('timeout', TimeoutException('write')),
      ('lost connection', const SocketException('write')),
    ]) {
      test('a write failed by a $cause is a failed action', () async {
        client.writeError = error;

        await expectLater(
          datasource.addRecord(const ArchiveEntry(roomId: '!a')),
          throwsA(
            isA<ArchivedRoomActionFailedException>().having(
              (failure) => failure.cause,
              'cause',
              error,
            ),
          ),
        );
      });
    }
  }

  void droppingTheLocalCopy() {
    late FakeArchiveRoom room;

    setUp(() {
      room = FakeArchiveRoom('!a', client, membership: Membership.leave);
      client.rooms.add(room);
    });

    test('a left room is dropped by id', () async {
      await datasource.removeLocalRoom('!a');

      expect(client.database.forgotten, ['!a']);
      expect(client.rooms, isEmpty);
    });

    test('a joined room is kept', () async {
      room.membership = Membership.join;

      await datasource.removeLocalRoom('!a');

      expect(client.database.forgotten, isEmpty);
      expect(client.rooms, [room]);
    });

    test(
      'a room joined again by a sync that holds the database is kept',
      () async {
        final sync = Completer<void>();
        unawaited(client.database.transaction(() => sync.future));

        final drop = datasource.removeLocalRoom('!a');
        room.membership = Membership.join;
        sync.complete();
        await drop;

        expect(client.database.forgotten, isEmpty);
        expect(client.rooms, [room]);
      },
    );

    test(
      'a room joined again while its database copy is dropped stays listed',
      () async {
        final forgetting = Completer<void>();
        client.database.gate = forgetting.future;

        final drop = datasource.removeLocalRoom('!a');
        await pumpEventQueue();
        room.membership = Membership.join;
        forgetting.complete();
        await drop;

        expect(client.rooms, [room]);
      },
    );
  }

  void askingTheServerWhatIsForgotten() {
    test('only the rooms the server no longer has are forgotten', () async {
      client.serverRooms = RoomsUpdate(
        leave: {'!left': LeftRoomUpdate()},
        join: {'!joined': JoinedRoomUpdate()},
        invite: {'!invited': InvitedRoomUpdate()},
        knock: {'!knocked': KnockRoomUpdate()},
      );

      expect(
        await datasource.forgottenAmong({
          '!left',
          '!joined',
          '!invited',
          '!knocked',
          '!gone',
        }),
        {'!gone'},
      );
    });

    test('the request covers the left rooms and names only these', () async {
      await datasource.forgottenAmong({'!a', '!b'});

      final filter = client.syncFilters.single;
      expect(filter.room?.includeLeave, isTrue);
      expect(filter.room?.rooms, ['!a', '!b']);
      expect(filter.room?.timeline?.limit, 1);
      expect(filter.accountData?.types, isEmpty);
      expect(filter.presence?.types, isEmpty);
    });

    test('many rooms are asked for in requests of 50', () async {
      final forgotten = await datasource.forgottenAmong({
        for (var i = 0; i < 120; i++) '!$i',
      });

      expect(forgotten, hasLength(120));
      expect(client.syncFilters.map((filter) => filter.room?.rooms?.length), [
        50,
        50,
        20,
      ]);
    });

    test('the request leaves the presence of the user alone', () async {
      await datasource.forgottenAmong({'!a'});

      expect(client.syncPresences, [PresenceType.unavailable]);
    });

    test('a server that cannot answer fails the check', () async {
      client.syncError = matrixError('M_UNKNOWN');

      await expectLater(
        datasource.forgottenAmong({'!a'}),
        throwsA(isA<ArchivedRoomActionFailedException>()),
      );
    });
  }

  void aDepartureAForget() {
    Future<void> departure() =>
        datasource.addRecord(const ArchiveEntry(roomId: '!a'));
    Future<void> forget() => datasource.dropForgotten('!a');
    Future<void> join() => datasource.markRejoined(['!a']);

    for (final (order, steps, recorded, forgotten) in [
      ('departure, forget, join', [departure, forget, join], false, false),
      ('departure, join, forget', [departure, join, forget], false, true),
      ('forget, departure, join', [forget, departure, join], false, false),
      ('forget, join, departure', [forget, join, departure], true, false),
      ('join, departure, forget', [join, departure, forget], false, true),
      ('join, forget, departure', [join, forget, departure], false, true),
    ]) {
      for (final isRetried in [false, true]) {
        test('queued as $order apply in that order, '
            '${isRetried ? 'behind a retry' : 'without a retry'}', () async {
          final gate = holdQueue();
          if (isRetried) client.nextWriteErrors.add(TimeoutException('write'));

          final queued = [for (final step in steps) step()];
          gate.complete();
          await Future.wait(queued);
          await pumpEventQueue();

          expect(serverIds().contains('!a'), recorded);
          expect(sessions.of(client).isForgotten('!a'), forgotten);
        });
      }
    }
  }
}

void main() {
  final harness = _Harness();
  setUp(harness.prepare);
  test('concurrent records are all kept', harness.concurrentRecordsAreAllKept);
  test(
    'forgetting a room that has no record writes nothing',
    harness.forgettingARoomThatHasNoRecord,
  );
  test(
    'a forgotten room loses its record and is marked forgotten',
    harness.aForgottenRoomLosesItsRecord,
  );
  test(
    'a forgotten room whose record cannot be removed is marked and reported',
    harness.aForgottenRoomWhoseRecordCannot,
  );
  test(
    'a room forgotten in one account is still recorded in another',
    harness.aRoomForgottenInOneAccount,
  );
  test(
    'a join queued after a forget clears the mark',
    harness.aJoinQueuedAfterAForgetClears,
  );
  test(
    'a forget queued after a join keeps the mark',
    harness.aForgetQueuedAfterAJoinKeeps,
  );
  test(
    'a departure queued after a forget is not recorded',
    harness.aDepartureQueuedAfterAForget,
  );
  test(
    'a join of forgotten rooms lets only the departures queued after it be recorded',
    harness.aJoinOfForgottenRoomsLetsOnly,
  );
  test(
    'a record that cannot be written is reported',
    harness.aRecordThatCannotBeWritten,
  );
  harness.registerWriteFailures();
  test(
    'a programmer error in a write is not hidden',
    harness.aProgrammerErrorInAWrite,
  );
  test(
    'a record written after a logout is a typed error',
    harness.aRecordWrittenAfterALogout,
  );
  test(
    'an unreadable archive stops the write',
    harness.anUnreadableArchiveStopsTheWrite,
  );
  group('dropping the local copy of a room', harness.droppingTheLocalCopy);
  group(
    'asking the server what is forgotten',
    harness.askingTheServerWhatIsForgotten,
  );
  group(
    'a departure, a forget and a join of the same room',
    harness.aDepartureAForget,
  );
}
