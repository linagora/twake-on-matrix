import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/policy/poll_tally.dart';
import 'package:twake_chat/domain/poll/usecases/watch_poll_usecase.dart';

import '../../../pages/poll/fake_poll_source.dart';
import '../poll_fixtures.dart';

const _f = PollFixtures();
const _ref = PollRef(roomId: '!room:example.com', pollEventId: r'$poll');
const _tally = PollTally();

void main() {
  test('publishes the tallied poll of each snapshot', () async {
    final source = FakePollSource();
    final useCase = WatchPollUseCase(source: source, tally: _tally);
    final snapshot = _f.snapshot(
      responses: [
        _f.response(PollFixtures.bob, ['sushi'], 1),
      ],
    );

    final first = useCase.execute(_ref).first;
    source.snapshots.add(snapshot);

    final poll = await first;
    expect(poll, _tally.read(snapshot));
    expect(poll.totalVotes, 1);
  });
}
