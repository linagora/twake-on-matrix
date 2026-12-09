import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_response.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';
import 'package:twake_chat/domain/poll/policy/poll_tally.dart';

import '../poll_fixtures.dart';

const _f = PollFixtures();
const _tally = PollTally();

Map<String, int> _votes(Poll poll) => {
  for (final option in poll.options) option.id: option.votes,
};

Poll _read(
  List<PollResponse> responses, {
  List<DateTime> validEndTimes = const [],
}) => _tally.read(
  _f.snapshot(responses: responses, validEndTimes: validEndTimes),
);

void _expectCounts(Poll poll, Map<String, int> votes, {required int total}) {
  expect(_votes(poll), votes);
  expect(poll.totalVotes, total);
}

void main() {
  test('counts one vote per person, the last one', _lastVoteCounts);
  test('a vote sent after the end is not counted', _voteAfterEndIgnored);
  test('the earliest valid end closes the poll', _earliestEndWins);
  test('an unknown option id within the limit spoils the vote', _spoiled);
  test(
    'keeps the first max selections, a repeat counted once',
    _capsSelections,
  );
  test('reads my own choice', _ownChoice);
  test('an open poll lets me vote, and its author end it', _openPermissions);
  test('an ended poll lets nobody vote or end it', _endedPermissions);
  test('hides results of an undisclosed poll until the end', _undisclosed);
  test('lets nobody vote or end it until every vote is loaded', _notLoaded);
}

void _lastVoteCounts() {
  final poll = _read([
    _f.response(PollFixtures.bob, ['sushi'], 2),
    _f.response(PollFixtures.bob, ['pizza'], 1),
    _f.response(PollFixtures.carol, ['pizza'], 3),
  ]);
  _expectCounts(poll, {'pizza': 1, 'sushi': 1, 'salad': 0}, total: 2);
}

void _voteAfterEndIgnored() {
  final poll = _read(
    [
      _f.response(PollFixtures.bob, ['pizza'], 1),
      _f.response(PollFixtures.bob, ['sushi'], 5),
    ],
    validEndTimes: [_f.at(3)],
  );
  _expectCounts(poll, {'pizza': 1, 'sushi': 0, 'salad': 0}, total: 1);
  expect(poll.isEnded, isTrue);
}

void _earliestEndWins() {
  final poll = _tally.read(
    _f.snapshot(
      responses: [
        _f.response(PollFixtures.bob, ['pizza'], 4),
      ],
      validEndTimes: [_f.at(9), _f.at(3)],
    ),
  );
  expect(poll.totalVotes, 0);
}

void _spoiled() {
  final poll = _read([
    _f.response(PollFixtures.bob, ['pizza'], 1),
    _f.response(PollFixtures.bob, ['unknown'], 2),
    _f.response(PollFixtures.carol, ['unknown', 'salad'], 3),
    _f.response(PollFixtures.alice, ['salad', 'unknown'], 4),
  ]);
  _expectCounts(poll, {'pizza': 0, 'sushi': 0, 'salad': 1}, total: 1);
}

void _capsSelections() {
  final poll = _tally.read(
    _f.snapshot(
      start: _f.start(maxSelections: 2),
      responses: [
        _f.response(PollFixtures.bob, ['pizza', 'sushi', 'salad'], 1),
        _f.response(PollFixtures.alice, ['salad', 'salad', 'pizza'], 2),
      ],
    ),
  );
  expect(_votes(poll), {'pizza': 1, 'sushi': 1, 'salad': 1});
}

void _ownChoice() {
  final poll = _tally.read(
    _f.snapshot(
      userId: PollFixtures.bob,
      responses: [
        _f.response(PollFixtures.bob, ['sushi'], 1),
        _f.response(PollFixtures.carol, ['pizza'], 2),
      ],
    ),
  );
  expect(poll.ownOptionIds, ['sushi']);
}

void _openPermissions() {
  final asAuthor = _tally.read(_f.snapshot());
  final asOther = _tally.read(_f.snapshot(userId: PollFixtures.bob));
  expect(asAuthor.canVote, isTrue);
  expect(asAuthor.canEnd, isTrue);
  expect(asOther.canVote, isTrue);
  expect(asOther.canEnd, isFalse);
  final noVote = _tally.read(_f.snapshot().copyWith(userMayRespond: false));
  expect(noVote.canVote, isFalse);
  expect(noVote.canEnd, isTrue);
  final noEnd = _tally.read(_f.snapshot().copyWith(userMayEnd: false));
  expect(noEnd.canVote, isTrue);
  expect(noEnd.canEnd, isFalse);
}

void _endedPermissions() {
  final poll = _tally.read(_f.snapshot(validEndTimes: [_f.at(1)]));
  expect(poll.canVote, isFalse);
  expect(poll.canEnd, isFalse);
}

void _undisclosed() {
  final open = _tally.read(_f.snapshot(start: _f.start(isDisclosed: false)));
  final ended = _tally.read(
    _f.snapshot(start: _f.start(isDisclosed: false), validEndTimes: [_f.at(1)]),
  );
  expect(open.showsResults, isFalse);
  expect(ended.showsResults, isTrue);
  expect(_tally.read(_f.snapshot()).showsResults, isTrue);
}

void _notLoaded() {
  for (final votesLoad in [PollVotesLoad.loading, PollVotesLoad.incomplete]) {
    final poll = _tally.read(_f.snapshot().copyWith(votesLoad: votesLoad));
    expect(poll.votesLoad, votesLoad);
    expect(poll.canVote, isFalse);
    expect(poll.canEnd, isFalse);
    expect(poll.showsResults, isFalse);
  }
}
