import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/domain/poll/policy/poll_choice.dart';
import 'package:twake_chat/domain/poll/usecases/vote_poll_usecase.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';

import '../../../pages/poll/fake_poll_source.dart';
import '../poll_fixtures.dart';

const _f = PollFixtures();
const _ref = PollRef(roomId: '!room:example.com', pollEventId: r'$poll');

VotePollUseCase _useCase(
  FakePollSource source, [
  RoomSendQueueService? queue,
]) => VotePollUseCase(
  source: source,
  choice: const PollChoice(),
  sendQueue: queue ?? RoomSendQueueService(),
);

Future<FakePollSource> _choose(Poll poll, String optionId) async {
  final source = FakePollSource();
  await _useCase(source).execute(_ref, poll, optionId);
  return source;
}

void main() {
  test('sends the next choice', () async {
    final source = await _choose(_f.poll(), 'pizza');
    expect(source.votes, [
      ['pizza'],
    ]);
  });

  test('sends nothing when I press my single choice again', () async {
    final source = await _choose(_f.poll(ownOptionIds: ['pizza']), 'pizza');
    expect(source.votes, isEmpty);
  });

  test('sends nothing when I may not vote', () async {
    final source = await _choose(_f.poll(canVote: false), 'pizza');
    expect(source.votes, isEmpty);
  });

  test('lets a failed vote reach the caller', () async {
    final source = FakePollSource()..failure = const PollVoteFailed(_ref);
    final useCase = _useCase(source);
    await expectLater(
      useCase.execute(_ref, _f.poll(), 'pizza'),
      throwsA(isA<PollVoteFailed>()),
    );
  });

  test('waits for the sends already queued in the room, such as the ones '
      'a previous run left pending', () async {
    final source = FakePollSource();
    final queue = RoomSendQueueService();
    final resumed = Completer<void>();
    final resume = queue.enqueue(_ref.roomId, () => resumed.future);
    final vote = _useCase(source, queue).execute(_ref, _f.poll(), 'pizza');
    await pumpEventQueue();
    expect(source.votes, isEmpty);
    resumed.complete();
    await resume;
    await vote;
    expect(source.votes, [
      ['pizza'],
    ]);
  });
}
