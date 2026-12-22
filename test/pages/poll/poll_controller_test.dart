import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_source.provider.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/entities/poll_snapshot.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/pages/poll/providers/poll_controller.dart';

import '../../domain/poll/poll_fixtures.dart';
import 'fake_poll_source.dart';

const _f = PollFixtures();
const _ref = PollRef(roomId: '!room:example.com', pollEventId: r'$poll');

class _Harness {
  _Harness() {
    container = ProviderContainer.test(
      overrides: [pollSourceProvider.overrideWithValue(source)],
    );
    container.listen(pollControllerProvider(_ref), (_, _) {});
  }

  final source = FakePollSource();
  late final ProviderContainer container;

  PollController get controller =>
      container.read(pollControllerProvider(_ref).notifier);

  Future<Poll> publish(PollSnapshot snapshot) async {
    source.snapshots.add(snapshot);
    await pumpEventQueue();
    return container.read(pollControllerProvider(_ref)).requireValue;
  }
}

void main() {
  test('publishes the tallied poll of each snapshot', _publishes);
  test('sends the next choice when I press an option', _votes);
  test('sends nothing when I press my single choice again', _sameChoice);
  test('ends an open poll of mine', _ends);
  test('does not end a poll I may not end', _cannotEnd);
  test('lets a failed vote reach the caller', _voteFails);
  test(
    'lets a vote refused after it shows reach the caller, while the next '
    'ballot, built on it, goes out whole',
    _voteRefusedAfterShown,
  );
  test('lets an end refused after it shows reach the caller', _endRefused);
  test('builds a quick second choice on the first one', _quickChoices);
  test('drops a queued choice once the poll is left', _leftWhileVoting);
}

Future<void> _publishes() async {
  final h = _Harness();
  final poll = await h.publish(
    _f.snapshot(
      responses: [
        _f.response(PollFixtures.bob, ['sushi'], 1),
      ],
    ),
  );
  expect(poll.totalVotes, 1);
  expect(poll.question, 'Lunch?');
}

Future<void> _votes() async {
  final h = _Harness();
  await h.publish(_f.snapshot());
  await h.controller.choose('pizza');
  expect(h.source.votes, [
    ['pizza'],
  ]);
}

Future<void> _sameChoice() async {
  final h = _Harness();
  await h.publish(
    _f.snapshot(
      responses: [
        _f.response(PollFixtures.alice, ['pizza'], 1),
      ],
    ),
  );
  await h.controller.choose('pizza');
  expect(h.source.votes, isEmpty);
}

Future<void> _ends() async {
  final h = _Harness();
  await h.publish(_f.snapshot());
  await h.controller.end();
  expect(h.source.ends, 1);
}

Future<void> _cannotEnd() async {
  final h = _Harness();
  await h.publish(_f.snapshot(userId: PollFixtures.bob));
  await h.controller.end();
  await h.publish(_f.snapshot(validEndTimes: [_f.at(1)]));
  await h.controller.end();
  expect(h.source.ends, 0);
}

Future<void> _voteFails() async {
  final h = _Harness();
  await h.publish(_f.snapshot());
  h.source.failure = const PollVoteFailed(_ref);
  await expectLater(
    h.controller.choose('pizza'),
    throwsA(isA<PollVoteFailed>()),
  );
}

Future<void> _voteRefusedAfterShown() async {
  final h = _Harness();
  await h.publish(_f.snapshot(start: _f.start(maxSelections: 2)));
  final firstAnswer = Completer<void>();
  final secondAnswer = Completer<void>();
  h.source.answers.addAll([firstAnswer, secondAnswer]);
  final first = h.controller.choose('pizza');
  await pumpEventQueue();
  await h.publish(
    _f.snapshot(
      start: _f.start(maxSelections: 2),
      responses: [
        _f.response(PollFixtures.alice, ['pizza'], 1),
      ],
    ),
  );
  final second = h.controller.choose('sushi');
  await pumpEventQueue();
  expect(h.source.votes, [
    ['pizza'],
    ['pizza', 'sushi'],
  ]);
  firstAnswer.completeError(const PollVoteFailed(_ref));
  secondAnswer.complete();
  await expectLater(first, throwsA(isA<PollVoteFailed>()));
  await second;
}

Future<void> _endRefused() async {
  final h = _Harness();
  await h.publish(_f.snapshot());
  final answer = Completer<void>();
  h.source.answers.add(answer);
  final end = h.controller.end();
  await pumpEventQueue();
  answer.completeError(const PollEndFailed(_ref));
  await expectLater(end, throwsA(isA<PollEndFailed>()));
}

Future<void> _quickChoices() async {
  final h = _Harness();
  await h.publish(_f.snapshot(start: _f.start(maxSelections: 2)));
  final gate = h.source.gate = Completer<void>();
  final first = h.controller.choose('pizza');
  final second = h.controller.choose('sushi');
  await pumpEventQueue();
  await h.publish(
    _f.snapshot(
      start: _f.start(maxSelections: 2),
      responses: [
        _f.response(PollFixtures.alice, ['pizza'], 1),
      ],
    ),
  );
  gate.complete();
  await first;
  await second;
  expect(h.source.votes, [
    ['pizza'],
    ['pizza', 'sushi'],
  ]);
}

Future<void> _leftWhileVoting() async {
  final h = _Harness();
  await h.publish(_f.snapshot(start: _f.start(maxSelections: 2)));
  final gate = h.source.gate = Completer<void>();
  final first = h.controller.choose('pizza');
  final second = h.controller.choose('sushi');
  await pumpEventQueue();
  h.container.dispose();
  gate.complete();
  await first;
  await second;
  expect(h.source.votes, [
    ['pizza'],
  ]);
}
