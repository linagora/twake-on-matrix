import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/account_data/sources/account_data_write_retry.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/signed_out_archived_rooms.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';

import '../../../fixtures/fake_archive_client.dart';
import '../../../fixtures/fake_retry_time.dart';

class _SpySession extends ArchivedRoomsSession {
  final StreamController<void> controller = StreamController.broadcast();

  @override
  Stream<void> get forgets => controller.stream;
}

class _SpySessions extends ArchivedRoomsSessions {
  _SpySessions(this.session);

  final _SpySession session;

  @override
  ArchivedRoomsSession of(Object account) => session;
}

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

  Matcher failedBy(Object? cause) => isA<ArchivedRoomActionFailedException>()
      .having((exception) => exception.cause, 'cause', cause);

  Matcher get timedOut => failedBy(isA<TimeoutException>());

  void expectFailsAfter(
    Duration limit,
    Future<Object?> Function() action,
    Matcher failure,
  ) => fakeAsync((async) {
    Object? error;
    var settled = false;
    action().then(
      (_) {
        settled = true;
      },
      onError: (Object exception) {
        error = exception;
        settled = true;
      },
    );

    async.elapse(limit - const Duration(milliseconds: 1));
    expect(settled, isFalse);

    async.elapse(const Duration(milliseconds: 1));
    expect(error, failure);
  });

  FakeArchiveRoom leftRoom(String id, {MatrixEvent? own}) =>
      FakeArchiveRoom(id, client, membership: Membership.leave)
        ..ownMember = own;

  void archive(FakeArchiveRoom room, {List<MatrixEvent> timeline = const []}) =>
      client.archived.add(
        ArchivedRoom(
          room: room,
          timeline: _Timeline([
            for (final event in timeline) Event.fromMatrixEvent(event, room),
          ]),
        ),
      );

  int Function() countChanges(Stream<void> changes) {
    var count = 0;
    final subscription = changes.listen((_) => count++);
    addTearDown(subscription.cancel);
    return () => count;
  }

  List<Object?> serverIds() => [
    for (final room in client.serverContent!['rooms'] as List)
      (room as Map)['roomId'],
  ];

  Future<void> noSyncedArchiveIsEmpty() async {
    expect(await datasource.readRecords(), isEmpty);
  }

  Future<void> recordsComeFromTheSyncedAccountData() async {
    client
      ..readError = matrixError('M_UNKNOWN')
      ..accountData['app.twake.chat.archived_rooms'] = BasicEvent(
        type: 'app.twake.chat.archived_rooms',
        content: {
          'rooms': [
            {'roomId': '!a', 'name': 'A', 'isDirect': false, 'leftAt': 5},
          ],
        },
      );

    final records = await datasource.readRecords();

    expect(records.single.roomId, '!a');
    expect(client.calls, isEmpty);
  }

  Future<void> aLocalStoreThatFailsToLoad() async {
    client.loading = Future.error(Exception('database'));

    await expectLater(
      datasource.readRecords(),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );
    await expectLater(
      datasource.readLeftRooms(),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );
  }

  Future<void> leftRoomsComeFromTheLocalRooms() async {
    client.rooms.addAll([
      leftRoom('!synced', own: departure('leave', from: 'join', at: 7)),
      FakeArchiveRoom('!joined', client),
    ]);

    final rooms = await datasource.readLeftRooms();

    expect(rooms.single.roomId, '!synced');
    expect(rooms.single.hasHistory, isTrue);
    expect(rooms.single.leftAt, DateTime.fromMillisecondsSinceEpoch(7));
    expect(client.calls, isEmpty);
  }

  Future<void> serverRoomsComeFromTheArchiveSync() async {
    final kept = leftRoom('!kept', own: departure('leave', from: 'join'));
    client.rooms.add(kept);
    archive(kept);
    archive(leftRoom('!remote', own: departure('ban', from: 'join')));

    final rooms = await datasource.readServerRooms();

    expect(client.calls, ['loadArchive']);
    expect(
      {for (final room in rooms) room.roomId: room.hasHistory},
      {'!kept': true, '!remote': false},
    );
  }

  Future<void> aServerRoomTakesItsDepartureFromItsTimeline() async {
    archive(
      leftRoom('!remote', own: departure('leave', from: 'join', at: 7)),
      timeline: [departure('leave', from: 'join', at: 42)],
    );

    final rooms = await datasource.readServerRooms();

    expect(rooms.single.leftAt, DateTime.fromMillisecondsSinceEpoch(42));
  }

  Future<void> aDeclinedInvitationInTheTimelineIsSkipped(String from) async {
    archive(
      leftRoom('!declined'),
      timeline: [departure('leave', from: from, at: 42)],
    );

    expect(await datasource.readServerRooms(), isEmpty);
  }

  Future<void> aFailedArchiveSyncIsATypedError() async {
    client.archiveError = matrixError('M_UNKNOWN');

    await expectLater(
      datasource.readServerRooms(),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );
  }

  Future<void> aDeclinedInvitationIsNotArchived(String from) async {
    client.rooms.add(
      leftRoom('!declined', own: departure('leave', from: from)),
    );

    expect(await datasource.readLeftRooms(), isEmpty);
  }

  Future<void> aRoomThatCannotBeReadIsSkipped() async {
    client.rooms.addAll([
      leftRoom('!broken')..nameError = Exception('name'),
      leftRoom('!kept'),
    ]);

    final rooms = await datasource.readLeftRooms();

    expect(rooms.map((room) => room.roomId), ['!kept']);
  }

  Future<void> aRoomForgottenInTheAppReadsAsForgotten() async {
    sessions.of(client).markForgotten('!a');

    expect(datasource.isForgotten('!a'), isTrue);
    expect(datasource.isForgotten('!b'), isFalse);
  }

  void joinedAndInvitedRoomsArePresent() {
    client.rooms.addAll([
      FakeArchiveRoom('!joined', client),
      FakeArchiveRoom('!invited', client, membership: Membership.invite),
      leftRoom('!left'),
    ]);

    expect(datasource.presentRoomIds(), {'!joined', '!invited'});
  }

  void reading() {
    test('no synced archive reads as an empty list', noSyncedArchiveIsEmpty);
    test(
      'records come from the synced account data, with no request',
      recordsComeFromTheSyncedAccountData,
    );
    test(
      'a local store that fails to load is a typed error',
      aLocalStoreThatFailsToLoad,
    );
    test(
      'left rooms come from the local rooms, with no archive sync',
      leftRoomsComeFromTheLocalRooms,
    );
    test(
      'server rooms come from the archive sync',
      serverRoomsComeFromTheArchiveSync,
    );
    test(
      'a server room takes its departure from its timeline first',
      aServerRoomTakesItsDepartureFromItsTimeline,
    );
    for (final from in ['invite', 'knock']) {
      test(
        'a server room its timeline shows left from $from is skipped',
        () => aDeclinedInvitationInTheTimelineIsSkipped(from),
      );
      test(
        'a room left from $from is not an archived room',
        () => aDeclinedInvitationIsNotArchived(from),
      );
    }
    test(
      'a failed archive sync is a typed error',
      aFailedArchiveSyncIsATypedError,
    );
    test(
      'a room that cannot be read is skipped, not the whole list',
      aRoomThatCannotBeReadIsSkipped,
    );
    test(
      'a room forgotten in the app reads as forgotten',
      aRoomForgottenInTheAppReadsAsForgotten,
    );
    test(
      'joined and invited rooms are present',
      joinedAndInvitedRoomsArePresent,
    );
  }

  Future<void> aRefusedJoinAsksForAnInvitation(MatrixException error) async {
    client.joinError = error;

    await expectLater(
      datasource.join('!a'),
      throwsA(isA<ArchivedRoomInvitationRequiredException>()),
    );
  }

  Future<void> aRefusedJoinKeepsTheMark() async {
    sessions.of(client).markForgotten('!a');
    client.joinError = matrixError('M_FORBIDDEN');

    await expectLater(
      datasource.join('!a'),
      throwsA(isA<ArchivedRoomInvitationRequiredException>()),
    );
    expect(sessions.of(client).isForgotten('!a'), isTrue);
  }

  Future<void> aJoinClearsTheMark() async {
    sessions.of(client).markForgotten('!a');

    await datasource.join('!a');

    expect(client.calls, ['join !a']);
    expect(sessions.of(client).isForgotten('!a'), isFalse);
  }

  Future<void> aRejoinWhileAForgetIsQueuedEndsUnmarked() async {
    final gate = Completer<void>();
    client.writeGate = gate.future;
    unawaited(datasource.addRecord(const ArchiveEntry(roomId: '!b')));

    final forget = datasource.dropForgotten('!a');
    final join = datasource.join('!a');
    gate.complete();
    await Future.wait([forget, join]);

    expect(sessions.of(client).isForgotten('!a'), isFalse);
  }

  Future<void> aRejoinedRoomWaitsForTheSync(
    List<Room> known,
    List<String> calls,
  ) async {
    client.rooms.addAll(known);

    await datasource.waitForJoin('!a');

    expect(client.calls, calls);
  }

  Future<void> aWaitFailedForAnotherReason() async {
    const failure = SocketException('sync');
    client.roomSyncError = failure;

    await expectLater(datasource.waitForJoin('!a'), throwsA(failedBy(failure)));
  }

  void joining() {
    for (final (answer, error) in [
      ('M_FORBIDDEN', matrixError('M_FORBIDDEN')),
      ('M_NOT_FOUND', matrixError('M_NOT_FOUND')),
      (
        '404 without an error code',
        MatrixException(
          http.Response('{"errcode":"M_UNRECOGNIZED","error":"gone"}', 404),
        ),
      ),
    ]) {
      test(
        'a join refused with $answer asks for a new invitation',
        () => aRefusedJoinAsksForAnInvitation(error),
      );
    }
    test(
      'a refused join keeps the room marked as forgotten',
      aRefusedJoinKeepsTheMark,
    );
    test(
      'a join lets the next leave of the room be recorded again',
      aJoinClearsTheMark,
    );
    test(
      'a rejoin made while a forget is queued ends unmarked',
      aRejoinWhileAForgetIsQueuedEndsUnmarked,
    );
    test(
      'a rejoined room already in the sync is not waited for',
      () => aRejoinedRoomWaitsForTheSync([FakeArchiveRoom('!a', client)], []),
    );
    test(
      'a rejoin wait that fails for another reason is a failed action',
      aWaitFailedForAnotherReason,
    );
    test(
      'a rejoined room is waited for until the sync brings it',
      () => aRejoinedRoomWaitsForTheSync([], ['wait !a']),
    );
  }

  Future<void> anActionFailedBy(
    void Function(Object error) arrange,
    Future<void> Function() action,
    Exception error,
  ) async {
    arrange(error);

    await expectLater(action(), throwsA(failedBy(error)));
    expect(client.database.forgotten, isEmpty);
  }

  void actionFailures() {
    for (final (cause, error) in [
      ('rate limit', matrixError(MatrixError.M_LIMIT_EXCEEDED.name)),
      (
        'soft logout',
        MatrixException.fromJson({
          'errcode': MatrixError.M_UNKNOWN_TOKEN.name,
          'soft_logout': true,
        }),
      ),
      ('timeout', TimeoutException('request')),
      ('lost connection', const SocketException('request')),
    ]) {
      test(
        'a join failed by a $cause is a failed action',
        () => anActionFailedBy(
          (error) => client.joinError = error,
          () => datasource.join('!a'),
          error,
        ),
      );
      test(
        'a forget failed by a $cause is a failed action',
        () => anActionFailedBy(
          (error) => client.forgetError = error,
          () => datasource.forget('!a'),
          error,
        ),
      );
    }
  }

  Future<void> forgetDropsTheLocalRoom() async {
    client.rooms.add(leftRoom('!a'));

    await datasource.forget('!a');

    expect(client.calls, ['forget !a']);
    expect(client.database.forgotten, ['!a']);
    expect(client.rooms, isEmpty);
  }

  Future<void> aRoomGoneOnTheServerIsForgotten(MatrixException error) async {
    client
      ..forgetError = error
      ..rooms.add(leftRoom('!a'));

    await datasource.forget('!a');

    expect(client.database.forgotten, ['!a']);
  }

  Future<void> aFailedForgetKeepsTheLocalRoom() async {
    client
      ..forgetError = matrixError('M_UNKNOWN')
      ..rooms.add(leftRoom('!a'));

    await expectLater(
      datasource.forget('!a'),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );
    expect(client.rooms, hasLength(1));
  }

  void forgetting() {
    test('forget drops the local room by id', forgetDropsTheLocalRoom);
    test(
      'a room already forgotten on the server is a success',
      () => aRoomGoneOnTheServerIsForgotten(matrixError('M_NOT_FOUND')),
    );
    test(
      'a forget answered 404 without an error code is a success',
      () => aRoomGoneOnTheServerIsForgotten(
        MatrixException(
          http.Response('{"errcode":"M_UNRECOGNIZED","error":"gone"}', 404),
        ),
      ),
    );
    test(
      'a failed forget keeps the local room',
      aFailedForgetKeepsTheLocalRoom,
    );
  }

  ArchivedRoomsDatasourceImpl timedBy(FakeAsync async) =>
      ArchivedRoomsDatasourceImpl(
        client,
        sessions,
        AccountDataWriteRetry(
          now: async.getClock(DateTime.utc(2026)).now,
          random: FixedRandom(0),
        ),
      );

  void aRequestWithNoAnswerFreesTheQueue(
    void Function(Future<void>? gate) hold,
  ) => fakeAsync((async) {
    final datasource = timedBy(async);
    hold(Completer<void>().future);
    Object? failure;
    var nextDone = false;
    datasource
        .addRecord(const ArchiveEntry(roomId: '!a'))
        .then(
          (_) {},
          onError: (Object error) {
            failure = error;
          },
        );
    datasource
        .addRecord(const ArchiveEntry(roomId: '!b'))
        .then((_) => nextDone = true);
    async.elapse(const Duration(seconds: 31));
    hold(null);

    async.elapse(const Duration(seconds: 30) - const Duration(milliseconds: 1));
    expect(nextDone, isFalse);

    async.elapse(const Duration(milliseconds: 1));
    expect(failure, timedOut);
    expect(nextDone, isTrue);
    expect(serverIds(), ['!b']);
  });

  void deadlines() {
    for (final (name, arrange, limit, action, failure) in [
      (
        'an archive sync with no answer in 30 s is a failed action',
        () => client.archiveLoad = Completer<void>().future,
        const Duration(seconds: 30),
        () => datasource.readServerRooms(),
        timedOut,
      ),
      (
        'a rejoined room the sync does not bring in 10 s is reported',
        () => client.roomSync = Completer<void>().future,
        const Duration(seconds: 10),
        () => datasource.waitForJoin('!a'),
        isA<ArchivedRoomNotSyncedException>(),
      ),
      (
        'a join with no answer in 30 s is a failed action',
        () => client.requestGate = Completer<void>().future,
        const Duration(seconds: 30),
        () => datasource.join('!a'),
        timedOut,
      ),
      (
        'a forget with no answer in 30 s is a failed action',
        () => client.requestGate = Completer<void>().future,
        const Duration(seconds: 30),
        () => datasource.forget('!a'),
        timedOut,
      ),
    ]) {
      test(name, () {
        arrange();

        expectFailsAfter(limit, action, failure);
      });
    }
    for (final (request, hold) in [
      ('read', (Future<void>? gate) => client.requestGate = gate),
      ('write', (Future<void>? gate) => client.writeGate = gate),
    ]) {
      test(
        'a record $request with no answer fails after a second try of 30 s '
        'and frees the queue',
        () => aRequestWithNoAnswerFreesTheQueue(hold),
      );
    }
  }

  Future<void> aSyncIsAChange(
    void Function() arrange,
    SyncUpdate update,
    int expected,
  ) async {
    final changes = countChanges(datasource.watchChanges());

    arrange();
    client.onSync.add(update);
    await pumpEventQueue();

    expect(changes(), expected);
  }

  Future<void> aForgetIsAChange({
    required bool hasRecord,
    required bool removalFails,
  }) async {
    if (hasRecord) {
      await datasource.addRecord(const ArchiveEntry(roomId: '!a'));
    }
    final seenAtAnnounce = <(bool, bool)>[];
    datasource.watchChanges().listen(
      (_) => seenAtAnnounce.add((
        datasource.isForgotten('!a'),
        client.serverContent != null && serverIds().contains('!a'),
      )),
    );
    if (removalFails) client.writeError = matrixError('M_UNKNOWN');

    final forget = datasource.dropForgotten('!a');
    await (removalFails ? expectLater(forget, throwsA(anything)) : forget);
    await pumpEventQueue();

    expect(seenAtAnnounce, [(true, hasRecord && removalFails)]);
  }

  Future<void> aRoomDroppedByAnotherClient({
    required List<Membership> here,
    required bool isForgotten,
  }) async {
    for (final membership in here) {
      client.rooms.add(FakeArchiveRoom('!a', client, membership: membership));
    }
    final changes = countChanges(datasource.watchChanges());

    await datasource.removeLocalRoom('!a');
    await pumpEventQueue();

    expect(datasource.isForgotten('!a'), isForgotten);
    expect(changes(), isForgotten ? 1 : 0);
  }

  Future<void> aDepartureSyncedAfterItsForget({
    required Membership now,
    required bool isListed,
  }) async {
    final room = FakeArchiveRoom('!a', client);
    client.rooms.add(room);
    await datasource.dropForgotten('!a');
    room.membership = now;
    final changes = countChanges(datasource.watchChanges());

    await datasource.addRecord(const ArchiveEntry(roomId: '!a'));
    await pumpEventQueue();

    expect(changes(), isListed ? 0 : 1);
    final left = await datasource.readLeftRooms();
    expect(left, isEmpty);
    expect(client.rooms, hasLength(isListed ? 1 : 0));
    expect(client.serverContent, isNull);
  }

  Future<void> aForgetAfterItsDepartureSynced({
    required Membership now,
    required bool recordFails,
  }) async {
    client.rooms.add(FakeArchiveRoom('!a', client, membership: now));
    client.writeError = recordFails ? matrixError('M_UNKNOWN') : null;
    await datasource
        .addRecord(const ArchiveEntry(roomId: '!a'))
        .catchError((_) {}, test: (error) => error is ArchivedRoomsException);

    await datasource.dropForgotten('!a');

    expect(client.rooms, hasLength(now == Membership.join ? 1 : 0));
  }

  Future<void> aForgetWhoseLocalDropFails() async {
    client.rooms.add(
      FakeArchiveRoom('!a', client, membership: Membership.leave),
    );
    client.database.forgetError = Exception('database closed');
    final changes = countChanges(datasource.watchChanges());

    await datasource.dropForgotten('!a');
    await pumpEventQueue();

    expect(client.rooms, hasLength(1));
    expect(datasource.isForgotten('!a'), isTrue);
    expect(changes(), 1);
  }

  Future<void> aRoomLeftAgainBehindASlowWrite() async {
    client.rooms.add(
      FakeArchiveRoom('!a', client, membership: Membership.leave),
    );
    await datasource.dropForgotten('!a');
    client.rooms.add(
      FakeArchiveRoom('!a', client, membership: Membership.leave),
    );
    final write = Completer<void>();
    client.writeGate = write.future;

    final steps = [
      datasource.addRecord(const ArchiveEntry(roomId: '!b')),
      datasource.addRecord(const ArchiveEntry(roomId: '!a')),
      datasource.markRejoined(['!a']),
      datasource.addRecord(const ArchiveEntry(roomId: '!a')),
    ];
    write.complete();
    await Future.wait(steps);

    expect(client.rooms, hasLength(1));
  }

  Future<void> aDepartureNotForgottenKeepsItsRoom() async {
    client.rooms.add(
      FakeArchiveRoom('!a', client, membership: Membership.leave),
    );

    await datasource.addRecord(const ArchiveEntry(roomId: '!a'));

    expect(client.rooms, hasLength(1));
  }

  Future<void> aDropBehindAPendingWriteIsAnnouncedAtOnce() async {
    final write = Completer<void>();
    client.writeGate = write.future;
    final added = datasource.addRecord(const ArchiveEntry(roomId: '!b'));
    final seenAtAnnounce = <bool>[];
    datasource.watchChanges().listen(
      (_) => seenAtAnnounce.add(datasource.isForgotten('!a')),
    );

    await datasource.removeLocalRoom('!a');
    await pumpEventQueue();
    expect(seenAtAnnounce, [true]);

    write.complete();
    await added;
  }

  Future<void> theForgetsStopWhenTheListenerStops({
    required bool syncEnds,
  }) async {
    final session = _SpySession();
    final spied = ArchivedRoomsDatasourceImpl(
      client,
      _SpySessions(session),
      FakeRetryTime().retry,
    );
    final subscription = spied.watchChanges().listen((_) {}, onDone: () {});
    await pumpEventQueue();
    expect(session.controller.hasListener, isTrue);

    if (syncEnds) {
      await client.onSync.close();
    } else {
      await subscription.cancel();
    }
    await pumpEventQueue();

    expect(session.controller.hasListener, isFalse);
  }

  Future<void> aSyncErrorReachesTheListener() async {
    final failure = Exception('sync');
    final errors = <Object>[];
    var closed = false;
    datasource.watchChanges().listen(
      (_) {},
      onError: errors.add,
      onDone: () => closed = true,
    );

    client.onSync.addError(failure);
    await client.onSync.close();
    await pumpEventQueue();

    expect(errors, [failure]);
    expect(closed, isTrue);
  }

  Future<void> everyListenerSeesTheSameChange() async {
    final changes = datasource.watchChanges();
    final first = countChanges(changes);
    final second = countChanges(changes);

    client.rooms.add(FakeArchiveRoom('!a', client));
    client.onSync.add(SyncUpdate(nextBatch: '1'));
    await pumpEventQueue();

    expect((first(), second()), (1, 1));
  }

  Future<void> aListenerThatStopsStopsWatching() async {
    final sync = ObservedSync();
    client.onSync = sync;

    final subscription = datasource.watchChanges().listen((_) {});
    await pumpEventQueue();
    expect(sync.hasListener, isTrue);

    await subscription.cancel();

    expect(sync.hasListener, isFalse);
  }

  void watching() {
    for (final (name, arrange, update, expected) in [
      (
        'a sync that changes nothing is no change',
        () {},
        SyncUpdate(nextBatch: '1'),
        0,
      ),
      (
        'a sync of the archive account data is a change',
        () {},
        SyncUpdate(
          nextBatch: '1',
          accountData: [
            BasicEvent(type: 'app.twake.chat.archived_rooms', content: {}),
          ],
        ),
        1,
      ),
      (
        'a room joined since the last sync is a change',
        () => client.rooms.add(FakeArchiveRoom('!a', client)),
        SyncUpdate(nextBatch: '1'),
        1,
      ),
      (
        'a room left in the sync is a change',
        () {},
        SyncUpdate(
          nextBatch: '1',
          rooms: RoomsUpdate(leave: {'!a': LeftRoomUpdate()}),
        ),
        1,
      ),
    ]) {
      test(name, () => aSyncIsAChange(arrange, update, expected));
    }
    test(
      'a sync error reaches the listener and the sync end closes it',
      aSyncErrorReachesTheListener,
    );
    test(
      'the account id is the signed-in user',
      () => expect(datasource.accountId, myUserId),
    );
    test('a forget of a room with no record is a change', () async {
      await aForgetIsAChange(hasRecord: false, removalFails: false);
    });
    test('a forget that removes its record is a change', () async {
      await aForgetIsAChange(hasRecord: true, removalFails: false);
    });
    test('a forget that fails to remove its record is a change', () async {
      await aForgetIsAChange(hasRecord: true, removalFails: true);
    });
    test('a departure synced after its forget drops the left room', () async {
      await aDepartureSyncedAfterItsForget(
        now: Membership.leave,
        isListed: false,
      );
    });
    test('a room joined again after its forget is kept', () async {
      await aDepartureSyncedAfterItsForget(
        now: Membership.join,
        isListed: true,
      );
    });
    for (final recordFails in [false, true]) {
      final record = recordFails ? 'without its record' : 'with its record';
      test('a forget after its departure drops the left room $record', () {
        return aForgetAfterItsDepartureSynced(
          now: Membership.leave,
          recordFails: recordFails,
        );
      });
    }
    test(
      'a forget whose local drop fails is still announced',
      aForgetWhoseLocalDropFails,
    );
    test('a forget of a room joined again keeps the room', () async {
      await aForgetAfterItsDepartureSynced(
        now: Membership.join,
        recordFails: false,
      );
    });
    test(
      'a room joined and left again behind a slow write keeps its history',
      aRoomLeftAgainBehindASlowWrite,
    );
    test(
      'a departure that was not forgotten keeps its room',
      aDepartureNotForgottenKeepsItsRoom,
    );
    test('a left room dropped by another client is a change', () async {
      await aRoomDroppedByAnotherClient(
        here: [Membership.leave],
        isForgotten: true,
      );
    });
    test('a server-only room dropped by another client is a change', () async {
      await aRoomDroppedByAnotherClient(here: [], isForgotten: true);
    });
    for (final membership in [Membership.join, Membership.invite]) {
      test(
        'a room now in ${membership.name} whose record is dropped is kept',
        () =>
            aRoomDroppedByAnotherClient(here: [membership], isForgotten: false),
      );
    }
    test(
      'a room dropped behind a pending write is marked and announced at once',
      aDropBehindAPendingWriteIsAnnouncedAtOnce,
    );
    test('a listener that stops stops watching the forgets', () async {
      await theForgetsStopWhenTheListenerStops(syncEnds: false);
    });
    test('the end of the sync stops watching the forgets', () async {
      await theForgetsStopWhenTheListenerStops(syncEnds: true);
    });
    test(
      'every listener of the changes sees the same change',
      everyListenerSeesTheSameChange,
    );
    test(
      'a listener that stops listening stops watching the sync',
      aListenerThatStopsStopsWatching,
    );
  }

  Future<void> aFailedWriteDoesNotBlockTheNext() async {
    client.writeError = matrixError('M_UNKNOWN');
    await expectLater(
      datasource.addRecord(const ArchiveEntry(roomId: '!a')),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );

    client.writeError = null;
    await datasource.addRecord(const ArchiveEntry(roomId: '!b'));

    expect(serverIds(), ['!b']);
  }

  Future<void> twoAccountsKeepTheirOwnMarksAndWrites() async {
    final other = FakeArchiveClient()..userID = '@other:example.org';
    final otherDatasource = ArchivedRoomsDatasourceImpl(
      other,
      sessions,
      FakeRetryTime().retry,
    );
    final stuck = Completer<void>();
    client
      ..writeGate = stuck.future
      ..serverContent = {
        'rooms': [
          {'roomId': '!a'},
        ],
      };
    other.serverContent = {
      'rooms': [
        {'roomId': '!a'},
      ],
    };

    final pending = datasource.dropForgotten('!a');
    await otherDatasource.addRecord(const ArchiveEntry(roomId: '!b'));

    expect(sessions.of(client).isForgotten('!a'), isTrue);
    expect(sessions.of(other).isForgotten('!a'), isFalse);
    expect(other.serverContent?['rooms'], [
      containsPair('roomId', '!b'),
      containsPair('roomId', '!a'),
    ]);

    stuck.complete();
    await pending;
    expect(serverIds(), isEmpty);
  }

  void writing() {
    test(
      'a failed write does not block the next one',
      aFailedWriteDoesNotBlockTheNext,
    );
    test(
      'two accounts keep their own marks and their own writes',
      twoAccountsKeepTheirOwnMarksAndWrites,
    );
  }
}

void _signedOut() {
  const signedOut = SignedOutArchivedRooms();

  test('nobody signed in has no account, no changes and no rooms', () async {
    expect(signedOut.accountId, isNull);
    expect(await signedOut.watchChanges().isEmpty, isTrue);
    expect(signedOut.presentRoomIds(), isEmpty);
  });

  for (final (name, action) in [
    ('readRecords', signedOut.readRecords),
    ('readLeftRooms', signedOut.readLeftRooms),
    ('readServerRooms', signedOut.readServerRooms),
    ('join', () => signedOut.join('!a')),
    ('removeRecord', () => signedOut.removeRecord('!a')),
    ('waitForJoin', () => signedOut.waitForJoin('!a')),
    ('forget', () => signedOut.forget('!a')),
    ('dropForgotten', () => signedOut.dropForgotten('!a')),
  ]) {
    test(
      '$name with nobody signed in says so',
      () => expectLater(
        action(),
        throwsA(isA<ArchivedRoomsNoAccountException>()),
      ),
    );
  }
}

void main() {
  final harness = _Harness();
  setUp(harness.prepare);
  group('reading the archive', harness.reading);
  group('joining an archived room', harness.joining);
  group('a failed join or forget', harness.actionFailures);
  group('forgetting an archived room', harness.forgetting);
  group('deadlines', harness.deadlines);
  group('watching the archive', harness.watching);
  group('writing records', harness.writing);
  group('with nobody signed in', _signedOut);
}

class _Timeline extends Fake implements Timeline {
  _Timeline(this.events);

  @override
  final List<Event> events;
}
