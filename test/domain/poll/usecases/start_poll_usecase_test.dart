import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/domain/poll/policy/new_poll_rules.dart';
import 'package:twake_chat/domain/poll/usecases/start_poll_usecase.dart';

import '../fake_new_poll_source.dart';
import '../poll_fixtures.dart';

const _f = PollFixtures();
const _roomId = '!room:example.com';

StartPollUseCase _useCase(FakeNewPollSource source) =>
    StartPollUseCase(source: source, rules: const NewPollRules());

Future<void> _expectRejected(NewPoll poll) async {
  final source = FakeNewPollSource();
  await expectLater(
    _useCase(source).execute(_roomId, poll),
    throwsA(isA<PollStartFailed>()),
  );
  expect(source.started, isEmpty);
}

void main() {
  test('starts a poll that meets the rules', () async {
    final source = FakeNewPollSource();
    final poll = _f.newPoll();
    await _useCase(source).execute(_roomId, poll);
    expect(source.started, [(roomId: _roomId, poll: poll)]);
  });

  test('sends nothing when the question is blank', () async {
    await _expectRejected(_f.newPoll(question: '  '));
  });

  test('sends nothing when there are too few options', () async {
    await _expectRejected(_f.newPoll().copyWith(options: const ['Pizza']));
  });

  test('lets a failed start reach the caller', () async {
    final source = FakeNewPollSource()
      ..failure = const PollStartFailed(_roomId);
    await expectLater(
      _useCase(source).execute(_roomId, _f.newPoll()),
      throwsA(isA<PollStartFailed>()),
    );
  });
}
