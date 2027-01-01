import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/rejoin_archived_room_usecase.dart';

import '../../../fixtures/fake_archive_client.dart';
import '../../../fixtures/fake_retry_time.dart';

class _Harness {
  late FakeArchiveClient client;
  late ArchivedRoomsSessions sessions;
  late FakeRetryTime time;
  late ArchivedRoomsDatasourceImpl datasource;

  void prepare() {
    client = FakeArchiveClient();
    sessions = ArchivedRoomsSessions();
    time = FakeRetryTime();
    datasource = ArchivedRoomsDatasourceImpl(client, sessions, time.retry);
  }

  MatrixException rateLimit({int? retryAfterMs}) => MatrixException.fromJson({
    'errcode': MatrixError.M_LIMIT_EXCEEDED.name,
    'retry_after_ms': ?retryAfterMs,
  });

  void serverHas(List<String> roomIds) => client.serverContent = {
    'rooms': [
      for (final roomId in roomIds) {'roomId': roomId},
    ],
  };

  List<Object?> serverIds() => [
    for (final room in (client.serverContent?['rooms'] as List?) ?? const [])
      (room as Map)['roomId'],
  ];

  Future<void> depart(String roomId) =>
      datasource.addRecord(ArchiveEntry(roomId: roomId));

  Future<void> aRateLimitedDepartureIsRecorded() async {
    client.nextWriteErrors.add(rateLimit(retryAfterMs: 4000));

    await depart('!a');

    expect(serverIds(), ['!a']);
    expect(time.waits, [const Duration(seconds: 4)]);
  }

  /// The retries wait until the returned completer completes.
  Completer<void> holdRetries() {
    final held = Completer<void>();
    time.onWait = () => held.future;
    return held;
  }

  /// A departure of '!a' whose first write fails.
  Future<void> departureFailingOnce() {
    client.nextWriteErrors.add(rateLimit());
    return depart('!a');
  }

  Iterable<LogEvent> archiveLogs() => Logs().outputEvents.where(
    (event) => event.title.startsWith('ArchivedRooms'),
  );

  Future<void> aForgetDoesNotWaitForItsRetry() async {
    serverHas(['!a', '!b']);
    client.rooms.add(
      FakeArchiveRoom('!a', client, membership: Membership.leave),
    );
    client.nextWriteErrors.add(TimeoutException('write'));
    final retries = holdRetries();
    var announced = 0;
    sessions.of(client).forgets.listen((_) => announced++);

    await datasource.dropForgotten('!a');

    expect(serverIds(), ['!a', '!b']);
    expect(sessions.of(client).isForgotten('!a'), isTrue);
    expect(client.rooms, isEmpty);
    expect(announced, 1);

    retries.complete();
    await pumpEventQueue();
    expect(serverIds(), ['!b']);
    expect(client.writeAttempts, 2);
  }

  Future<void> aRemovalThatKeepsFailingIsLoggedOnce() async {
    serverHas(['!a']);
    Logs().outputEvents.clear();
    client.writeError = TimeoutException('write');

    await datasource.dropForgotten('!a');
    await pumpEventQueue();

    expect(client.writeAttempts, 5);
    expect(archiveLogs(), hasLength(1));
  }

  Future<void> aForgetAfterARetryWaitsForItsRemoval() async {
    client.nextWriteErrors.add(rateLimit());
    await depart('!a');
    final write = Completer<void>();
    client.writeGate = write.future;
    var isDone = false;

    final forget = datasource.dropForgotten('!a').then((_) => isDone = true);
    await pumpEventQueue();
    expect(isDone, isFalse);

    write.complete();
    await forget;
    expect(serverIds(), isEmpty);
  }

  Future<void> aWriteThatKeepsFailingIsLoggedOnce() async {
    Logs().outputEvents.clear();
    client.writeError = const SocketException('offline');

    await expectLater(
      depart('!a'),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );

    expect(client.writeAttempts, 5);
    expect(archiveLogs(), hasLength(1));
  }

  Future<void> aRecordOfAnotherDeviceIsKept() async {
    client.nextWriteErrors.add(rateLimit());
    time.onWait = () async => serverHas(['!web']);

    await depart('!a');

    expect(serverIds(), ['!a', '!web']);
  }

  Future<void> aForgetDuringTheRetryWins({required bool thenRejoins}) async {
    final retries = holdRetries();
    final departure = departureFailingOnce();
    await pumpEventQueue();

    await datasource.dropForgotten('!a');
    if (thenRejoins) await datasource.join('!a');
    expect(client.writeAttempts, 1);

    retries.complete();
    await departure;
    await pumpEventQueue();
    expect(serverIds(), isEmpty);
    expect(sessions.of(client).isForgotten('!a'), !thenRejoins);
  }

  Future<void> aRejoinDoesNotWaitForTheRetry() async {
    final retries = holdRetries();
    final departure = departureFailingOnce();
    await pumpEventQueue();

    await RejoinArchivedRoomUseCase(datasource).execute('!a');
    expect(client.writeAttempts, 1);

    retries.complete();
    await departure;
    await pumpEventQueue();
    expect(client.writeAttempts, 3);
    expect(serverIds(), isEmpty);
  }

  Future<void> aLaterDepartureWaitsForTheRetry() async {
    client.nextWriteErrors.add(rateLimit());
    late Future<void> later;
    time.onWait = () async {
      later = depart('!b');
      await pumpEventQueue();
      expect(client.writeAttempts, 1);
    };

    await depart('!a');
    await later;

    expect(serverIds(), ['!b', '!a']);
  }

  Future<void> aLongWaitFreesTheQueue() async {
    client.nextWriteErrors.add(rateLimit(retryAfterMs: 61000));

    final refused = expectLater(
      depart('!a'),
      throwsA(isA<ArchivedRoomActionFailedException>()),
    );
    await depart('!b');
    await refused;

    expect(time.waits, isEmpty);
    expect(serverIds(), ['!b']);
  }

  Future<void> theAccountChangesDuringTheWait(String? userId) async {
    client.nextWriteErrors.add(rateLimit());
    time.onWait = () async => client.userID = userId;

    await expectLater(
      depart('!a'),
      throwsA(isA<ArchivedRoomsNoAccountException>()),
    );

    expect(client.writeAttempts, 1);
    expect(client.serverContent, isNull);
  }

  Future<void> theAccountChangesWhileTheListIsRead() async {
    final reading = Completer<void>();
    client.requestGate = reading.future;

    final refused = expectLater(
      depart('!a'),
      throwsA(isA<ArchivedRoomsNoAccountException>()),
    );
    await pumpEventQueue();
    client.userID = '@other:example.org';
    reading.complete();
    await refused;

    expect(client.writeAttempts, 0);
  }
}

void main() {
  final harness = _Harness();
  setUp(harness.prepare);

  test(
    'a departure refused by a rate limit is recorded after the wait the '
    'server asked for',
    harness.aRateLimitedDepartureIsRecorded,
  );
  test(
    'a forget ends while its removal waits to be tried again, and the record '
    'is removed in the background',
    harness.aForgetDoesNotWaitForItsRetry,
  );
  test(
    'a removal that keeps failing in the background is logged once',
    harness.aRemovalThatKeepsFailingIsLoggedOnce,
  );
  test(
    'a forget after the end of a retry waits for its removal',
    harness.aForgetAfterARetryWaitsForItsRemoval,
  );
  test(
    'a write that keeps failing stops after five attempts and is logged once',
    harness.aWriteThatKeepsFailingIsLoggedOnce,
  );
  test(
    'a record written by another device during the wait is kept',
    harness.aRecordOfAnotherDeviceIsKept,
  );
  for (final (steps, thenRejoins) in [
    ('a forget', false),
    ('a forget then a rejoin', true),
  ]) {
    test(
      '$steps while the departure is retried does not wait, and leaves no '
      'record',
      () => harness.aForgetDuringTheRetryWins(thenRejoins: thenRejoins),
    );
  }
  test(
    'a rejoin while the departure is retried does not wait, and leaves no '
    'record',
    harness.aRejoinDoesNotWaitForTheRetry,
  );
  test(
    'a departure queued during a retry is written after it',
    harness.aLaterDepartureWaitsForTheRetry,
  );
  test(
    'a server that asks for more than a minute does not hold the queue',
    harness.aLongWaitFreesTheQueue,
  );
  for (final (change, userId) in [
    ('a logout', null),
    ('a login to another account', '@other:example.org'),
  ]) {
    test(
      '$change during the wait stops the retry',
      () => harness.theAccountChangesDuringTheWait(userId),
    );
  }
  test(
    'a login to another account while the list is read stops the write',
    harness.theAccountChangesWhileTheListIsRead,
  );
}
