import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/domain/poll/policy/poll_choice.dart';
import 'package:twake_chat/domain/poll/usecases/vote_poll_usecase.dart';

import '../../../pages/poll/fake_poll_source.dart';
import '../poll_fixtures.dart';

const _f = PollFixtures();
const _ref = PollRef(roomId: '!room:example.com', pollEventId: r'$poll');

Future<FakePollSource> _choose(Poll poll, String optionId) async {
  final source = FakePollSource();
  await VotePollUseCase(
    source: source,
    choice: const PollChoice(),
  ).execute(_ref, poll, optionId);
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
    final useCase = VotePollUseCase(source: source, choice: const PollChoice());
    await expectLater(
      useCase.execute(_ref, _f.poll(), 'pizza'),
      throwsA(isA<PollVoteFailed>()),
    );
  });
}
