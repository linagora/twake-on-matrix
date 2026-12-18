import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/poll/models/poll_edit_resolver.dart';
import 'package:twake_chat/data/poll/models/poll_event_reader.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';

import '../../../domain/usecase/room/send_text_message_interactor_test.mocks.dart';
import '../poll_event_fixtures.dart';

const _resolver = PollEditResolver();
final _f = PollEventFixtures(MockRoom());
final PollStart _original = const PollEventReader().readStart(_f.start())!;

void main() {
  test('keeps the original start without edits', _noEdits);
  test('applies the latest edit of the creator', _latestEdit);
  test('ignores edits of others and votes', _ignoresOthers);
  test('edits of the same time resolve by event id', _sameTime);
}

void _noEdits() {
  expect(_resolver.current(_original, const []), _original);
}

void _latestEdit() {
  final start = _resolver.current(_original, [
    _f.live(_f.edit(r'$e2', PollEventFixtures.alice, 2)),
    _f.live(_f.edit(r'$e8', PollEventFixtures.alice, 8)),
    _f.live(_f.edit(r'$e3', PollEventFixtures.alice, 3)),
  ]);
  expect(start.question, 'Dinner at 8?');
  expect(start.creatorId, PollEventFixtures.alice);
}

void _sameTime() {
  final edits = [
    _f.live(_f.edit(r'$a', PollEventFixtures.alice, 5, question: 'First?')),
    _f.live(_f.edit(r'$b', PollEventFixtures.alice, 5, question: 'Second?')),
  ];
  expect(_resolver.current(_original, edits).question, 'Second?');
  expect(_resolver.current(_original, edits.reversed).question, 'Second?');
}

void _ignoresOthers() {
  final start = _resolver.current(_original, [
    _f.live(_f.edit(r'$e9', PollEventFixtures.bob, 9)),
    _f.live(_f.response(r'$v', PollEventFixtures.alice, ['pizza'], 4)),
  ]);
  expect(start, _original);
}
