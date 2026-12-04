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
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';

import '../../../domain/usecase/room/send_text_message_interactor_test.mocks.dart';
import '../../thread/thread_fixtures.dart';
import '../poll_event_fixtures.dart';

class _DecryptToVote extends Fake implements Encryption {
  @override
  Future<Event> decryptRoomEvent(
    Event event, {
    bool store = false,
    EventUpdateType updateType = EventUpdateType.timeline,
  }) async => Event(
    type: PollEventContent.responseType,
    content: {
      PollEventContent.responseType: {
        'answers': ['sushi'],
      },
    },
    eventId: event.eventId,
    senderId: event.senderId,
    originServerTs: event.originServerTs,
    room: event.room,
  );
}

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
    answerRelations(const []);
  }

  final room = MockRoom();
  final client = MockClient();
  final timeline = CachedStreamController<Event>();
  late final fixtures = PollEventFixtures(room);
  late final source = PollSourceImpl(
    client,
    writer: PollEventWriter(newOptionId: () => 'id'),
  );

  void answerRelations(List<MatrixEvent> chunk) => when(
    client.getRelatingEventsWithRelType(
      PollEventFixtures.roomId,
      PollEventFixtures.pollId,
      RelationshipTypes.reference,
      from: anyNamed('from'),
    ),
  ).thenAnswer((_) async => GetRelatingEventsWithRelTypeResponse(chunk: chunk));

  void answerSend(Future<String?> Function() send) => when(
    room.sendEvent(any, type: anyNamed('type')),
  ).thenAnswer((_) => send());

  Future<List<PollSnapshot>> firstSnapshots(int count) =>
      source.watchPoll(_poll).take(count).toList();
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
  when(h.room.encrypted).thenReturn(true);
  when(h.client.encryptionEnabled).thenReturn(true);
  when(h.client.encryption).thenReturn(_DecryptToVote());
  h.answerRelations([encryptedThreadReply(r'$enc', 1)]);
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
  Future<void> Function(PollSourceImpl source) send,
  Map<String, Object?> content,
  String type,
) async {
  final h = _Harness();
  h.answerSend(() async => r'$sent');
  await send(h.source);
  verify(h.room.sendEvent(content, type: type)).called(1);
}

Future<void> _sendFails() async {
  final h = _Harness();
  h.answerSend(() async => null);
  await expectLater(
    h.source.vote(_poll, ['pizza']),
    throwsA(isA<PollVoteFailed>()),
  );
  h.answerSend(() => Future.error(Exception('offline')));
  await expectLater(h.source.end(_poll), throwsA(isA<PollEndFailed>()));
}
