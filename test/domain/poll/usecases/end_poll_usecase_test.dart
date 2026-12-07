import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/usecases/end_poll_usecase.dart';

import '../../../pages/poll/fake_poll_source.dart';
import '../poll_fixtures.dart';

const _f = PollFixtures();
const _ref = PollRef(roomId: '!room:example.com', pollEventId: r'$poll');

Future<int> _endsAfterEnding({required bool canEnd}) async {
  final source = FakePollSource();
  await EndPollUseCase(
    source: source,
  ).execute(_ref, _f.poll().copyWith(canEnd: canEnd));
  return source.ends;
}

void main() {
  test('ends a poll I may end', () async {
    expect(await _endsAfterEnding(canEnd: true), 1);
  });

  test('sends nothing when I may not end the poll', () async {
    expect(await _endsAfterEnding(canEnd: false), 0);
  });
}
