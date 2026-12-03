import 'dart:math';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';

class PollEventWriter {
  PollEventWriter({String Function()? newOptionId})
    : _newOptionId = newOptionId ?? _randomId;

  static const disclosedKind = 'org.matrix.msc3381.poll.disclosed';
  static const endFallbackText = 'Ended poll';

  final String Function() _newOptionId;

  static final _random = Random.secure();

  static String _randomId() =>
      List.generate(16, (_) => _random.nextInt(36).toRadixString(36)).join();

  Map<String, Object?> start(NewPoll poll) => {
    PollEventContent.startType: {
      'question': {
        PollEventContent.mTextJsonKey: poll.question,
        'body': poll.question,
        'msgtype': MessageTypes.Text,
      },
      'kind': disclosedKind,
      'max_selections': poll.maxSelections,
      'answers': [
        for (final option in poll.options)
          {'id': _newOptionId(), PollEventContent.mTextJsonKey: option},
      ],
    },
    PollEventContent.mTextJsonKey: [
      poll.question,
      for (var i = 0; i < poll.options.length; i++)
        '${i + 1}. ${poll.options[i]}',
    ].join('\n'),
  };

  Map<String, Object?> response(String pollEventId, List<String> optionIds) => {
    'm.relates_to': _reference(pollEventId),
    PollEventContent.responseType: {'answers': optionIds},
  };

  Map<String, Object?> end(String pollEventId) => {
    'm.relates_to': _reference(pollEventId),
    PollEventContent.endType: <String, Object?>{},
    PollEventContent.mTextJsonKey: endFallbackText,
  };

  Map<String, Object?> _reference(String pollEventId) => {
    'rel_type': RelationshipTypes.reference,
    'event_id': pollEventId,
  };
}
