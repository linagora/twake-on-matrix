import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/poll/models/poll_event_writer.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';

PollEventWriter _writer() {
  var next = 0;
  return PollEventWriter(newOptionId: () => 'id${next++}');
}

void main() {
  test('writes a disclosed poll start with a numbered fallback', _start);
  test('writes a response as a reference to the poll', _response);
  test('writes an end as a reference with a fallback', _end);
  test('gives every option a different random id', _randomIds);
}

void _start() {
  final content = _writer().start(
    const NewPoll(
      question: 'Lunch?',
      options: ['Pizza', 'Sushi'],
      maxSelections: 2,
    ),
  );
  expect(content, {
    PollEventContent.startType: {
      'question': {
        PollEventContent.mTextJsonKey: 'Lunch?',
        'body': 'Lunch?',
        'msgtype': 'm.text',
      },
      'kind': 'org.matrix.msc3381.poll.disclosed',
      'max_selections': 2,
      'answers': [
        {'id': 'id0', PollEventContent.mTextJsonKey: 'Pizza'},
        {'id': 'id1', PollEventContent.mTextJsonKey: 'Sushi'},
      ],
    },
    PollEventContent.mTextJsonKey: 'Lunch?\n1. Pizza\n2. Sushi',
  });
}

void _response() {
  expect(_writer().response(r'$poll', ['id0']), {
    'm.relates_to': {'rel_type': 'm.reference', 'event_id': r'$poll'},
    PollEventContent.responseType: {
      'answers': ['id0'],
    },
  });
}

void _end() {
  expect(_writer().end(r'$poll'), {
    'm.relates_to': {'rel_type': 'm.reference', 'event_id': r'$poll'},
    PollEventContent.endType: <String, Object?>{},
    PollEventContent.mTextJsonKey: 'Ended poll',
  });
}

void _randomIds() {
  final content = PollEventWriter().start(
    const NewPoll(question: 'Q', options: ['A', 'B'], maxSelections: 1),
  );
  final answers =
      (content[PollEventContent.startType]! as Map)['answers'] as List;
  final ids = answers.map((answer) => (answer as Map)['id']).toSet();
  expect(ids, hasLength(2));
}
