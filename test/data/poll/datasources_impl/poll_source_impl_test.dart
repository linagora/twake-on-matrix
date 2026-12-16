import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:matrix/encryption.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_source_impl.dart';
import 'package:twake_chat/data/poll/models/poll_event_writer.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/entities/poll_snapshot.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';

import '../../../domain/usecase/room/send_text_message_interactor_test.mocks.dart';
import '../poll_event_fixtures.dart';

class _FakeEncryption extends Fake implements Encryption {
  _FakeEncryption(this.decrypt);

  Event Function(Event event) decrypt;

  @override
  Future<Event> decryptRoomEvent(
    Event event, {
    bool store = false,
    EventUpdateType updateType = EventUpdateType.timeline,
  }) async => decrypt(event);
}

Event _keepEncrypted(Event event) => event;

Event _toSushiVote(Event event) => Event(
  type: PollEventContent.responseType,
  content: {
    'm.relates_to': event.content['m.relates_to'],
    PollEventContent.responseType: {
      'answers': ['sushi'],
    },
  },
  eventId: event.eventId,
  senderId: event.senderId,
  originServerTs: event.originServerTs,
  room: event.room,
);

const _poll = PollRef(
  roomId: PollEventFixtures.roomId,
  pollEventId: PollEventFixtures.pollId,
);

class _Harness {
  _Harness() {
    when(room.id).thenReturn(PollEventFixtures.roomId);
    when(room.client).thenReturn(client);
    when(room.encrypted).thenReturn(false);
    when(room.canSendEvent(any)).thenReturn(true);
    when(room.getPowerLevelByUserId(any)).thenReturn(PowerLevel(0));
    when(
      room.getEventById(PollEventFixtures.pollId),
    ).thenAnswer((_) async => fixtures.start());
    when(client.getRoomById(PollEventFixtures.roomId)).thenReturn(room);
    when(client.userID).thenReturn(PollEventFixtures.bob);
    when(client.onTimelineEvent).thenReturn(timeline);
    when(client.onHistoryEvent).thenReturn(history);
    when(room.onSessionKeyReceived).thenReturn(keys);
    when(client.onSync).thenReturn(syncs);
    when(client.generateUniqueTransactionId()).thenReturn(txid);
    answerRelations(const []);
    answerRelations(const [], relType: RelationshipTypes.edit);
  }

  static const txid = 'txn1';
  final room = MockRoom();
  final client = MockClient();
  final timeline = CachedStreamController<Event>();
  final history = CachedStreamController<Event>();
  final keys = CachedStreamController<String>();
  final syncs = CachedStreamController<SyncUpdate>();
  late final fixtures = PollEventFixtures(room);
  late final source = PollSourceImpl(
    client,
    writer: PollEventWriter(newOptionId: () => 'id'),
  );

  void answerRelations(
    List<MatrixEvent> chunk, {
    String relType = RelationshipTypes.reference,
  }) => when(
    client.getRelatingEventsWithRelType(
      PollEventFixtures.roomId,
      PollEventFixtures.pollId,
      relType,
      from: anyNamed('from'),
    ),
  ).thenAnswer((_) async => GetRelatingEventsWithRelTypeResponse(chunk: chunk));

  _FakeEncryption encrypt(Event Function(Event event) decrypt) {
    final encryption = _FakeEncryption(decrypt);
    when(room.encrypted).thenReturn(true);
    when(client.encryptionEnabled).thenReturn(true);
    when(client.encryption).thenReturn(encryption);
    return encryption;
  }

  void answerSend(Future<String?> Function() send) => when(
    room.sendEvent(any, type: anyNamed('type'), txid: anyNamed('txid')),
  ).thenAnswer((_) => send());

  void showEcho(String txid) => timeline.add(
    Event.fromMatrixEvent(
      fixtures.response(txid, PollEventFixtures.bob, ['pizza'], 1)
        ..unsigned = {'transaction_id': txid},
      room,
      status: EventStatus.sending,
    ),
  );

  void answerPage(
    String? from,
    Future<GetRelatingEventsWithRelTypeResponse> Function() page,
  ) => when(
    client.getRelatingEventsWithRelType(
      PollEventFixtures.roomId,
      PollEventFixtures.pollId,
      RelationshipTypes.reference,
      from: from,
    ),
  ).thenAnswer((_) => page());

  Stream<PollSnapshot> afterVotesLoad() => source
      .watchPoll(_poll)
      .where((snapshot) => snapshot.votesLoad != PollVotesLoad.loading);

  Future<List<PollSnapshot>> firstSnapshots(int count) =>
      afterVotesLoad().take(count).toList();
}

void main() {
  test('reads the start and the votes already sent', _readsExisting);
  test('adds a live vote, and drops its local echo', _liveVote);
  test('drops a vote whose sending failed', _failedVoteDropped);
  test('decrypts the related events of an encrypted room', _decrypts);
  test('counts an end only from the author or a moderator', _validEnds);
  test('fails with PollNotFound when the start cannot be read', _notFound);
  test('sends a vote as a reference response', _sendsVote);
  test('sends an end as a reference end', _sendsEnd);
  test('throws a typed failure when sending fails', _sendFails);
  test('neither votes nor ends once the peer left the chat', _peerGone);
  test('a vote returns once shown, offline too', _voteShownOffline);
  test('an end returns once shown, offline too', _endShownOffline);
  test('a vote still fails when another echo shows', _voteFailsAfterOtherEcho);
  test('an end still fails when another echo shows', _endFailsAfterOtherEcho);
  test('a vote refused after its echo fails', _voteRefusedAfterEcho);
  test('an end refused after its echo fails', _endRefusedAfterEcho);
  test('drops a vote redacted while watched', _liveRedaction);
  test('ignores a vote already redacted', _loadedRedaction);
  test('counts an encrypted vote once its key arrives', _lateKey);
  test('applies the latest edit of the poll author', _loadedEdits);
  test('applies a live edit of the poll author only', _liveEdits);
  test('asks the encrypted level to vote in an encrypted room', _encLevel);
  test('asks the response level to vote in a plain room', _plainLevel);
  test('reads every page of votes', _pages);
  test('keeps the votes read before a page fails', _pageFails);
  test('keeps an event encrypted when it cannot be decrypted', _undecryptable);
  test('a repeated cursor stops paging, the votes stay incomplete', _cursor);
  test('drops a vote redacted while the votes load', _redactedWhileLoading);
  test('counts a vote whose key arrives while the votes load', _keyOnLoad);
  test('reads the right to vote again when power levels change', _levels);
  test('reads the right to vote again when the peer leaves', _peerLeaves);
  test('may end with the end level only', _endLevel);
  test('loads the votes again after a sync with a gap', _gap);
  test('drops a vote whose redaction comes with the history', _oldRedaction);
  test('keeps a redacted vote out when history brings it back', _lateVote);
  test('drops a vote that a reload returns redacted', _redactedOnReload);
  test('drops a vote that a full reload no longer returns', _goneOnReload);
  test('keeps a vote when the reload stops early', _keptOnFailedReload);
  test('keeps a vote that arrives while the reload runs', _keptDuringReload);
  test('keeps a vote still being sent across a reload', _echoOnReload);
  test('shows the poll before its votes are loaded', _startFirst);
  test('loads the votes again on the sync after a failed load', _retry);
  test('loads once more for the syncs that come during a load', _coalesced);
  test('stops loading again after three failed tries', _retryCap);
  test('a full load gives three new tries', _retryReset);
  test('syncs during a failing load use one try', _oneTryPerLoad);
  test('a load that ends after the watch is left publishes nothing', _left);
}

Future<void> _readsExisting() async {
  final h = _Harness();
  h.answerRelations([
    h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
  ]);
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.start.question, 'Lunch?');
  expect(snapshot.responses.single.optionIds, ['pizza']);
  expect(snapshot.userId, PollEventFixtures.bob);
  expect(snapshot.userMayRespond, isTrue);
}

Future<void> _liveVote() async {
  final h = _Harness();
  final snapshots = h.firstSnapshots(3);
  await pumpEventQueue();
  h.timeline.add(
    h.fixtures.live(
      h.fixtures.response('txn1', PollEventFixtures.bob, ['pizza'], 1),
    ),
  );
  final sent = h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1);
  h.timeline.add(
    h.fixtures.live(
      MatrixEvent.fromJson({
        ...sent.toJson(),
        'unsigned': {'transaction_id': 'txn1'},
      }),
    ),
  );
  final last = (await snapshots).last;
  expect(last.responses, hasLength(1));
}

Future<void> _failedVoteDropped() async {
  final h = _Harness();
  final snapshots = h.firstSnapshots(3);
  await pumpEventQueue();
  final echo = h.fixtures.response('txn1', PollEventFixtures.bob, ['pizza'], 1);
  h.timeline.add(h.fixtures.live(echo));
  h.timeline.add(
    Event.fromMatrixEvent(echo, h.room, status: EventStatus.error),
  );
  final all = await snapshots;
  expect(all[1].responses, hasLength(1));
  expect(all.last.responses, isEmpty);
}

Future<void> _decrypts() async {
  final h = _Harness();
  h.encrypt(_toSushiVote);
  h.answerRelations([h.fixtures.encryptedVote(r'$enc', 's1')]);
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.responses.single.optionIds, ['sushi']);
}

Future<void> _validEnds() async {
  final h = _Harness();
  h.answerRelations([
    h.fixtures.end(r'$byBob', PollEventFixtures.bob, 2),
    h.fixtures.end(r'$byAlice', PollEventFixtures.alice, 5),
  ]);
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.validEndTimes, [h.fixtures.at(5)]);
}

Future<void> _notFound() async {
  final h = _Harness();
  when(
    h.room.getEventById(PollEventFixtures.pollId),
  ).thenAnswer((_) async => null);
  await expectLater(h.source.watchPoll(_poll), emitsError(isA<PollNotFound>()));
}

Future<void> _sendsVote() => _expectSent(
  (source) => source.vote(_poll, ['pizza']),
  PollEventWriter().response(PollEventFixtures.pollId, ['pizza']),
  PollEventContent.responseType,
);

Future<void> _sendsEnd() => _expectSent(
  (source) => source.end(_poll),
  PollEventWriter().end(PollEventFixtures.pollId),
  PollEventContent.endType,
);

Future<void> _expectSent(
  Future<({Future<void> sent})> Function(PollSourceImpl source) send,
  Map<String, Object?> content,
  String type,
) async {
  final h = _Harness();
  h.answerSend(() async => r'$sent');
  await (await send(h.source)).sent;
  verify(h.room.sendEvent(content, type: type, txid: _Harness.txid)).called(1);
}

Future<void> _sendFails() async {
  final h = _Harness();
  h.answerSend(() async => null);
  await expectLater(
    _sent(h.source.vote(_poll, ['pizza'])),
    throwsA(isA<PollVoteFailed>()),
  );
  h.answerSend(() => Future.error(Exception('offline')));
  await expectLater(_sent(h.source.end(_poll)), throwsA(isA<PollEndFailed>()));
}

Future<void> _peerGone() async {
  final h = _Harness();
  when(h.room.isAbandonedDMRoom).thenReturn(true);
  h.answerSend(() async => r'$sent');
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.userMayRespond, isFalse);
  expect(snapshot.userMayEnd, isFalse);
  await expectLater(
    h.source.vote(_poll, ['pizza']),
    throwsA(isA<PollVoteFailed>()),
  );
  await expectLater(h.source.end(_poll), throwsA(isA<PollEndFailed>()));
  verifyNever(
    h.room.sendEvent(any, type: anyNamed('type'), txid: anyNamed('txid')),
  );
}

Future<void> _voteShownOffline() =>
    _returnsOnceShown((source) => source.vote(_poll, ['pizza']));

Future<void> _endShownOffline() =>
    _returnsOnceShown((source) => source.end(_poll));

Future<void> _sent(Future<({Future<void> sent})> send) async =>
    (await send).sent;

Future<void> _returnsOnceShown(
  Future<({Future<void> sent})> Function(PollSourceImpl source) send,
) async {
  final h = _Harness();
  h.answerSend(() {
    h.showEcho(_Harness.txid);
    return Completer<String?>().future;
  });
  await send(h.source).timeout(const Duration(seconds: 1));
}

Future<void> _voteFailsAfterOtherEcho() => _failsAfterOtherEcho(
  (source) => source.vote(_poll, ['pizza']),
  isA<PollVoteFailed>(),
);

Future<void> _endFailsAfterOtherEcho() =>
    _failsAfterOtherEcho((source) => source.end(_poll), isA<PollEndFailed>());

Future<void> _failsAfterOtherEcho(
  Future<({Future<void> sent})> Function(PollSourceImpl source) send,
  Matcher failure,
) async {
  final h = _Harness();
  h.answerSend(() async {
    h.showEcho('a-text-sent-before');
    await pumpEventQueue();
    throw Exception('refused');
  });
  await expectLater(_sent(send(h.source)), throwsA(failure));
}

Future<void> _voteRefusedAfterEcho() => _refusedAfterEcho(
  (source) => source.vote(_poll, ['pizza']),
  isA<PollVoteFailed>(),
);

Future<void> _endRefusedAfterEcho() =>
    _refusedAfterEcho((source) => source.end(_poll), isA<PollEndFailed>());

Future<void> _refusedAfterEcho(
  Future<({Future<void> sent})> Function(PollSourceImpl source) send,
  Matcher failure,
) async {
  final h = _Harness();
  final server = Completer<String?>();
  h.answerSend(() {
    h.showEcho(_Harness.txid);
    return server.future;
  });
  final shown = await send(h.source).timeout(const Duration(seconds: 1));
  server.completeError(
    MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
  );
  await expectLater(shown.sent, throwsA(failure));
}

Future<void> _liveRedaction() async {
  final h = _Harness();
  h.answerRelations([
    h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
  ]);
  final snapshots = h.firstSnapshots(2);
  await pumpEventQueue();
  h.timeline.add(h.fixtures.live(h.fixtures.redaction(r'$r', r'$v1')));
  final all = await snapshots;
  expect(all.first.responses, hasLength(1));
  expect(all.last.responses, isEmpty);
}

Future<void> _loadedRedaction() async {
  final h = _Harness();
  h.answerRelations([
    h.fixtures.redacted(
      h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
    ),
  ]);
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.responses, isEmpty);
}

Future<void> _lateKey() async {
  final h = _Harness();
  final encryption = h.encrypt(_keepEncrypted);
  h.answerRelations([h.fixtures.encryptedVote(r'$enc', 's1')]);
  final snapshots = h.firstSnapshots(2);
  await pumpEventQueue();
  encryption.decrypt = _toSushiVote;
  h.keys.add('other');
  h.keys.add('s1');
  final all = await snapshots;
  expect(all.first.responses, isEmpty);
  expect(all.last.responses.single.optionIds, ['sushi']);
}

Future<void> _loadedEdits() async {
  final h = _Harness();
  h.answerRelations([
    h.fixtures.edit(r'$e5', PollEventFixtures.alice, 5),
    h.fixtures.edit(r'$e7', PollEventFixtures.alice, 7),
    h.fixtures.edit(r'$e9', PollEventFixtures.bob, 9),
    h.fixtures.edit(r'$e6', PollEventFixtures.alice, 6),
  ], relType: RelationshipTypes.edit);
  final start = (await h.firstSnapshots(1)).single.start;
  expect(start.question, 'Dinner at 7?');
  expect(start.options.single.id, 'ramen');
  expect(start.creatorId, PollEventFixtures.alice);
}

Future<void> _liveEdits() async {
  final h = _Harness();
  final snapshots = h.firstSnapshots(3);
  await pumpEventQueue();
  h.timeline.add(
    h.fixtures.live(h.fixtures.edit(r'$e9', PollEventFixtures.bob, 9)),
  );
  h.timeline.add(
    h.fixtures.live(h.fixtures.edit(r'$e4', PollEventFixtures.alice, 4)),
  );
  final questions = [for (final s in await snapshots) s.start.question];
  expect(questions, ['Lunch?', 'Lunch?', 'Dinner at 4?']);
}

Future<void> _encLevel() =>
    _expectVoteLevel((h) => h.encrypt(_keepEncrypted), EventTypes.Encrypted);

Future<void> _plainLevel() =>
    _expectVoteLevel((_) {}, PollEventContent.responseType);

Future<void> _expectVoteLevel(
  void Function(_Harness h) arrange,
  String allowedType,
) async {
  final h = _Harness();
  arrange(h);
  when(h.room.canSendEvent(any)).thenReturn(false);
  when(h.room.canSendEvent(allowedType)).thenReturn(true);
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.userMayRespond, isTrue);
}

Future<void> _pages() async {
  final h = _Harness();
  h.answerPage(
    null,
    () async => GetRelatingEventsWithRelTypeResponse(
      chunk: [
        h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 2),
      ],
      nextBatch: 'page2',
    ),
  );
  h.answerPage(
    'page2',
    () async => GetRelatingEventsWithRelTypeResponse(
      chunk: [
        h.fixtures.response(r'$v2', PollEventFixtures.alice, ['sushi'], 3),
      ],
    ),
  );
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.responses.map((r) => r.senderId), [
    PollEventFixtures.bob,
    PollEventFixtures.alice,
  ]);
}

Future<void> _pageFails() async {
  final h = _Harness();
  h.answerPage(
    null,
    () async => GetRelatingEventsWithRelTypeResponse(
      chunk: [
        h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 2),
      ],
      nextBatch: 'page2',
    ),
  );
  h.answerPage('page2', () async => throw Exception('offline'));
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.responses.single.senderId, PollEventFixtures.bob);
  expect(snapshot.votesLoad, PollVotesLoad.incomplete);
}

Future<void> _undecryptable() async {
  final h = _Harness();
  h.encrypt((_) => throw Exception('no key'));
  h.answerRelations([h.fixtures.encryptedVote(r'$enc', 's1')]);
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.responses, isEmpty);
}

Future<void> _cursor() async {
  final h = _Harness();
  Future<GetRelatingEventsWithRelTypeResponse> samePage() async =>
      GetRelatingEventsWithRelTypeResponse(
        chunk: [
          h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 2),
        ],
        nextBatch: 'again',
      );
  h.answerPage(null, samePage);
  h.answerPage('again', samePage);
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.responses.single.senderId, PollEventFixtures.bob);
  expect(snapshot.votesLoad, PollVotesLoad.incomplete);
}

Future<void> _redactedWhileLoading() async {
  final h = _Harness();
  final page = Completer<GetRelatingEventsWithRelTypeResponse>();
  h.answerPage(null, () => page.future);
  final snapshots = h.firstSnapshots(1);
  await pumpEventQueue();
  h.timeline.add(h.fixtures.live(h.fixtures.redaction(r'$r', r'$v1')));
  await pumpEventQueue();
  page.complete(
    GetRelatingEventsWithRelTypeResponse(
      chunk: [
        h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
      ],
    ),
  );
  expect((await snapshots).single.responses, isEmpty);
}

Future<void> _keyOnLoad() async {
  final h = _Harness();
  late final _FakeEncryption encryption;
  encryption = h.encrypt((event) {
    encryption.decrypt = _toSushiVote;
    h.keys.add('s1');
    return event;
  });
  h.answerRelations([h.fixtures.encryptedVote(r'$enc', 's1')]);
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  await watching.cancel();
  expect(seen.last.responses.single.optionIds, ['sushi']);
}

Future<void> _levels() async {
  final h = _Harness();
  final snapshots = h.firstSnapshots(2);
  await pumpEventQueue();
  when(h.room.canSendEvent(any)).thenReturn(false);
  h.timeline.add(
    Event(
      type: EventTypes.RoomPowerLevels,
      content: const {'events_default': 50},
      eventId: r'$levels',
      senderId: PollEventFixtures.alice,
      originServerTs: h.fixtures.at(3),
      room: h.room,
    ),
  );
  final all = await snapshots;
  expect(all.first.userMayRespond, isTrue);
  expect(all.last.userMayRespond, isFalse);
}

Future<void> _peerLeaves() async {
  final h = _Harness();
  final snapshots = h.firstSnapshots(2);
  await pumpEventQueue();
  when(h.room.isAbandonedDMRoom).thenReturn(true);
  h.timeline.add(
    Event(
      type: EventTypes.RoomMember,
      content: const {'membership': 'leave'},
      eventId: r'$leave',
      senderId: PollEventFixtures.alice,
      stateKey: PollEventFixtures.alice,
      originServerTs: h.fixtures.at(3),
      room: h.room,
    ),
  );
  final all = await snapshots;
  expect(all.first.userMayRespond, isTrue);
  expect(all.last.userMayRespond, isFalse);
  expect(all.last.userMayEnd, isFalse);
}

Future<void> _endLevel() async {
  final h = _Harness();
  when(h.room.canSendEvent(any)).thenReturn(false);
  when(h.room.canSendEvent(PollEventContent.endType)).thenReturn(true);
  final snapshot = (await h.firstSnapshots(1)).single;
  expect(snapshot.userMayRespond, isFalse);
  expect(snapshot.userMayEnd, isTrue);
}

SyncUpdate _sync({required bool limited}) => SyncUpdate(
  nextBatch: 'next',
  rooms: RoomsUpdate(
    join: {
      PollEventFixtures.roomId: JoinedRoomUpdate(
        timeline: TimelineUpdate(limited: limited),
      ),
    },
  ),
);

Future<void> _gap() async {
  final h = _Harness();
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  h.answerRelations([
    h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
  ]);
  h.syncs.add(_sync(limited: false));
  await pumpEventQueue();
  expect(seen, hasLength(1));
  h.syncs.add(_sync(limited: true));
  await pumpEventQueue();
  await watching.cancel();
  expect(seen.last.responses.single.senderId, PollEventFixtures.bob);
}

Future<void> _redactedOnReload() async {
  final h = _Harness();
  final vote = h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1);
  h.answerRelations([vote]);
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  h.answerRelations([h.fixtures.redacted(vote)]);
  h.syncs.add(_sync(limited: true));
  await pumpEventQueue();
  await watching.cancel();
  expect(seen.first.responses, hasLength(1));
  expect(seen.last.responses, isEmpty);
}

Future<void> _goneOnReload() async {
  final h = _Harness();
  h.answerRelations([
    h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
  ]);
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  h.answerRelations(const []);
  h.syncs.add(_sync(limited: true));
  await pumpEventQueue();
  await watching.cancel();
  expect(seen.first.responses, hasLength(1));
  expect(seen.last.responses, isEmpty);
}

Future<void> _keptOnFailedReload() async {
  final h = _Harness();
  h.answerRelations([
    h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
  ]);
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  h.answerPage(null, () async => throw Exception('offline'));
  h.syncs.add(_sync(limited: true));
  await pumpEventQueue();
  await watching.cancel();
  expect(seen.last.votesLoad, PollVotesLoad.incomplete);
  expect(seen.last.responses, hasLength(1));
}

Future<void> _keptDuringReload() async {
  final h = _Harness();
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  final page = Completer<GetRelatingEventsWithRelTypeResponse>();
  h.answerPage(null, () => page.future);
  h.syncs.add(_sync(limited: true));
  await pumpEventQueue();
  h.timeline.add(
    h.fixtures.live(
      h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
    ),
  );
  await pumpEventQueue();
  page.complete(GetRelatingEventsWithRelTypeResponse(chunk: const []));
  await pumpEventQueue();
  await watching.cancel();
  expect(seen.last.votesLoad, PollVotesLoad.complete);
  expect(seen.last.responses, hasLength(1));
}

Future<void> _echoOnReload() async {
  final h = _Harness();
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  h.timeline.add(
    Event.fromMatrixEvent(
      h.fixtures.response('txn1', PollEventFixtures.bob, ['pizza'], 1),
      h.room,
      status: EventStatus.sending,
    ),
  );
  await pumpEventQueue();
  h.syncs.add(_sync(limited: true));
  await pumpEventQueue();
  await watching.cancel();
  expect(seen.last.votesLoad, PollVotesLoad.complete);
  expect(seen.last.responses, hasLength(1));
}

Future<void> _oldRedaction() async {
  final h = _Harness();
  h.answerRelations([
    h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
  ]);
  final snapshots = h.firstSnapshots(2);
  await pumpEventQueue();
  h.history.add(h.fixtures.live(h.fixtures.redaction(r'$r', r'$v1')));
  final all = await snapshots;
  expect(all.first.responses, hasLength(1));
  expect(all.last.responses, isEmpty);
}

Future<void> _lateVote() async {
  final h = _Harness();
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  h.timeline.add(h.fixtures.live(h.fixtures.redaction(r'$r', r'$v1')));
  await pumpEventQueue();
  h.history.add(
    h.fixtures.live(
      h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
    ),
  );
  await pumpEventQueue();
  await watching.cancel();
  expect(seen.last.responses, isEmpty);
}

Future<void> _startFirst() async {
  final h = _Harness();
  h.answerRelations([
    h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
  ]);
  final all = await h.source.watchPoll(_poll).take(2).toList();
  expect(all.first.start.question, 'Lunch?');
  expect(all.first.votesLoad, PollVotesLoad.loading);
  expect(all.first.responses, isEmpty);
  expect(all.last.votesLoad, PollVotesLoad.complete);
  expect(all.last.responses, hasLength(1));
}

Future<void> _retry() async {
  final h = _Harness();
  h.answerPage(null, () async => throw Exception('offline'));
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  h.answerRelations([
    h.fixtures.response(r'$v1', PollEventFixtures.bob, ['pizza'], 1),
  ]);
  h.syncs.add(_sync(limited: false));
  await pumpEventQueue();
  await watching.cancel();
  expect(seen.first.votesLoad, PollVotesLoad.incomplete);
  expect(seen.first.responses, isEmpty);
  expect(seen.last.votesLoad, PollVotesLoad.complete);
  expect(seen.last.responses, hasLength(1));
}

Future<void> _coalesced() async {
  final h = _Harness();
  final firstLoad = Completer<GetRelatingEventsWithRelTypeResponse>();
  var loads = 0;
  h.answerPage(null, () {
    loads++;
    return loads == 1
        ? firstLoad.future
        : Future.value(GetRelatingEventsWithRelTypeResponse(chunk: const []));
  });
  final watching = h.source.watchPoll(_poll).listen((_) {});
  await pumpEventQueue();
  h.syncs
    ..add(_sync(limited: true))
    ..add(_sync(limited: true));
  await pumpEventQueue();
  firstLoad.complete(GetRelatingEventsWithRelTypeResponse(chunk: const []));
  await pumpEventQueue();
  await watching.cancel();
  expect(loads, 2);
}

Future<void> _retryCap() async {
  final h = _Harness();
  var loads = 0;
  h.answerPage(null, () async {
    loads++;
    throw Exception('offline');
  });
  final seen = <PollSnapshot>[];
  final watching = h.afterVotesLoad().listen(seen.add);
  await pumpEventQueue();
  for (var sync = 0; sync < 5; sync++) {
    h.syncs.add(_sync(limited: false));
    await pumpEventQueue();
  }
  await watching.cancel();
  expect(loads, 4);
  expect(seen.last.votesLoad, PollVotesLoad.incomplete);
}

Future<void> _retryReset() async {
  final h = _Harness();
  var loads = 0;
  h.answerPage(null, () async {
    loads++;
    if (loads != 2) throw Exception('offline');
    return GetRelatingEventsWithRelTypeResponse(chunk: const []);
  });
  final watching = h.source.watchPoll(_poll).listen((_) {});
  await pumpEventQueue();
  h.syncs.add(_sync(limited: false));
  await pumpEventQueue();
  h.syncs.add(_sync(limited: true));
  await pumpEventQueue();
  for (var sync = 0; sync < 5; sync++) {
    h.syncs.add(_sync(limited: false));
    await pumpEventQueue();
  }
  await watching.cancel();
  expect(loads, 6);
}

Future<void> _left() async {
  final h = _Harness();
  final load = Completer<GetRelatingEventsWithRelTypeResponse>();
  h.answerPage(null, () => load.future);
  final seen = <PollSnapshot>[];
  final watching = h.source.watchPoll(_poll).listen(seen.add);
  await pumpEventQueue();
  await watching.cancel();
  load.complete(GetRelatingEventsWithRelTypeResponse(chunk: const []));
  await pumpEventQueue();
  expect(seen.single.votesLoad, PollVotesLoad.loading);
}

Future<void> _oneTryPerLoad() async {
  final h = _Harness();
  final slowLoad = Completer<GetRelatingEventsWithRelTypeResponse>();
  var loads = 0;
  h.answerPage(null, () {
    loads++;
    return loads == 2 ? slowLoad.future : Future.error(Exception('offline'));
  });
  final watching = h.source.watchPoll(_poll).listen((_) {});
  await pumpEventQueue();
  for (var sync = 0; sync < 3; sync++) {
    h.syncs.add(_sync(limited: false));
    await pumpEventQueue();
  }
  slowLoad.completeError(Exception('offline'));
  await pumpEventQueue();
  for (var sync = 0; sync < 5; sync++) {
    h.syncs.add(_sync(limited: false));
    await pumpEventQueue();
  }
  await watching.cancel();
  expect(loads, 4);
}
