import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/policy/poll_choice.dart';

import '../poll_fixtures.dart';

const _f = PollFixtures();
const _choice = PollChoice();

void main() {
  test('single answer: picks the pressed option', _singlePicks);
  test('single answer: pressing my choice again sends nothing', _singleSame);
  test('multiple answers: adds the pressed option', _multipleAdds);
  test('multiple answers: pressing a chosen option removes it', _removes);
  test('multiple answers: drops the oldest past the maximum', _dropsOldest);
  test('sends nothing when I may not vote', _cannotVote);
}

void _singlePicks() {
  expect(_choice.next(_f.poll(ownOptionIds: ['pizza']), 'sushi'), ['sushi']);
}

void _singleSame() {
  expect(_choice.next(_f.poll(ownOptionIds: ['pizza']), 'pizza'), isNull);
}

void _multipleAdds() {
  final poll = _f.poll(ownOptionIds: ['pizza'], maxSelections: 3);
  expect(_choice.next(poll, 'sushi'), ['pizza', 'sushi']);
}

void _removes() {
  final poll = _f.poll(ownOptionIds: ['pizza', 'sushi'], maxSelections: 3);
  expect(_choice.next(poll, 'pizza'), ['sushi']);
}

void _dropsOldest() {
  final poll = _f.poll(ownOptionIds: ['pizza', 'sushi'], maxSelections: 2);
  expect(_choice.next(poll, 'salad'), ['sushi', 'salad']);
}

void _cannotVote() {
  expect(_choice.next(_f.poll(canVote: false), 'pizza'), isNull);
}
