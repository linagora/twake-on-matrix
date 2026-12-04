import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/poll/models/poll_event_reader.dart';
import 'package:twake_chat/domain/poll/entities/poll_option.dart';
import 'package:twake_chat/domain/poll/entities/poll_response.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';

import '../../../domain/usecase/room/send_text_message_interactor_test.mocks.dart';
import '../poll_event_fixtures.dart';

const _reader = PollEventReader();
final _f = PollEventFixtures(MockRoom());

Map<String, Object?> _answer(String id, Object? text) => {
  'id': id,
  PollEventContent.mTextJsonKey: text,
};

void main() {
  test('reads a disclosed poll start', _readsStart);
  test('reads the texts other clients send', _readsOtherTexts);
  test('reads an undisclosed poll and defaults max selections', _undisclosed);
  test('keeps the first twenty options', _capsOptions);
  test('refuses a start without question or options', _refusesBroken);
  test('reads a response, and an empty one as no answer', _readsResponse);
  test('recognises an end event', _readsEnd);
}

void _readsStart() {
  expect(
    _reader.readStart(_f.start()),
    const PollStart(
      creatorId: PollEventFixtures.alice,
      question: 'Lunch?',
      options: [
        PollOption(id: 'pizza', text: 'Pizza'),
        PollOption(id: 'sushi', text: 'Sushi'),
      ],
      maxSelections: 1,
      isDisclosed: true,
    ),
  );
}

void _readsOtherTexts() {
  final start = _reader.readStart(
    _f.start(
      poll: {
        'question': {'body': 'Body question'},
        'answers': [
          {
            'id': 'a',
            'm.text': [
              {'body': 'Stable'},
            ],
          },
          {'id': 'b', 'body': 'Plain'},
          {'id': '', 'body': 'No id'},
        ],
      },
    ),
  );
  expect(start?.question, 'Body question');
  expect(start?.options.map((o) => o.text), ['Stable', 'Plain']);
}

void _undisclosed() {
  final start = _reader.readStart(
    _f.start(
      poll: {
        'question': 'Q',
        'kind': 'org.matrix.msc3381.poll.undisclosed',
        'max_selections': 0,
        'answers': [_answer('a', 'A')],
      },
    ),
  );
  expect(start?.isDisclosed, isFalse);
  expect(start?.maxSelections, 1);
}

void _capsOptions() {
  final start = _reader.readStart(
    _f.start(
      poll: {
        'question': 'Q',
        'answers': [for (var i = 0; i < 25; i++) _answer('$i', '$i')],
      },
    ),
  );
  expect(start?.options, hasLength(PollEventReader.maxOptions));
}

void _refusesBroken() {
  expect(_reader.readStart(_f.start(type: EventTypes.Message)), isNull);
  expect(
    _reader.readStart(
      _f.start(
        poll: {
          'question': '',
          'answers': [_answer('a', 'A')],
        },
      ),
    ),
    isNull,
  );
  expect(
    _reader.readStart(_f.start(poll: {'question': 'Q', 'answers': []})),
    isNull,
  );
}

void _readsResponse() {
  final vote = _f.live(_f.response(r'$v', PollEventFixtures.bob, ['a'], 2));
  expect(
    _reader.readResponse(vote),
    PollResponse(
      senderId: PollEventFixtures.bob,
      optionIds: const ['a'],
      sentAt: _f.at(2),
    ),
  );
  final empty = _f.live(_f.response(r'$e', PollEventFixtures.bob, [], 3));
  expect(_reader.readResponse(empty)?.optionIds, isEmpty);
  expect(_reader.readResponse(_f.start()), isNull);
}

void _readsEnd() {
  expect(
    _reader.isEnd(_f.live(_f.end(r'$end', PollEventFixtures.alice, 4))),
    isTrue,
  );
  expect(
    _reader.isEnd(_f.live(_f.response(r'$v', PollEventFixtures.bob, ['a'], 2))),
    isFalse,
  );
}
