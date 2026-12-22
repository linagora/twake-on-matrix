import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/assistant/entities/assistant_question.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';

class QuestionMessageReader {
  const QuestionMessageReader();

  static const _questionKey = 'app.twake.assistant.question';
  static const _maxEpochMilliseconds = 8640000000000000;
  static const _messageTypes = {
    EventTypes.Message,
    EventTypes.Sticker,
    EventTypes.Encrypted,
    ...PollEventTypes.starts,
  };

  Iterable<QuestionMessage> read(Timeline timeline) {
    if (!timeline.allowNewEvent) return const [];
    return timeline.events
        .where(_isMessage)
        .map((event) => _messageOf(event, timeline));
  }

  bool marksQuestion(Event event, Timeline timeline) =>
      _markOf(event, timeline) is AskedQuestionMark;

  bool _isMessage(Event event) =>
      _messageTypes.contains(event.type) &&
      (event.relationshipType != RelationshipTypes.edit ||
          event.type == EventTypes.Encrypted);

  QuestionMessage _messageOf(Event event, Timeline timeline) => QuestionMessage(
    eventId: event.eventId,
    senderId: event.senderId,
    sentAt: event.originServerTs,
    isSent: !event.status.isError && !event.status.isSending,
    isInThread: event.relationshipType == RelationshipTypes.thread,
    mark: _markOf(event, timeline),
  );

  QuestionMark _markOf(Event event, Timeline timeline) {
    if (event.redacted || event.type == EventTypes.Encrypted) {
      return const QuestionMark.unreadable();
    }
    final content = event.getDisplayEvent(timeline).content;
    if (!content.containsKey(_questionKey)) return const QuestionMark.none();
    if (content[_questionKey] case {
      'id': final String id,
      'expires_ts': final num expiresAt,
    } when id.isNotEmpty && expiresAt.isFinite) {
      return QuestionMark.asked(
        id: id,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
          expiresAt.clamp(0, _maxEpochMilliseconds).toInt(),
          isUtc: true,
        ),
      );
    }
    return const QuestionMark.unreadable();
  }
}
