import 'package:twake_chat/domain/assistant/entities/assistant_question.dart';

class OpenQuestionPolicy {
  const OpenQuestionPolicy();

  static const _maxAge = Duration(hours: 24);

  OpenQuestion? find({
    required Iterable<QuestionMessage> newestFirst,
    required String ownUserId,
    required Set<String> askerIds,
    required DateTime now,
  }) {
    for (final message in newestFirst) {
      if (message.senderId == ownUserId) {
        if (message.isSent) return null;
        continue;
      }
      if (message.isInThread || !askerIds.contains(message.senderId)) continue;
      switch (message.mark) {
        case NoQuestionMark():
          continue;
        case UnreadableQuestionMark():
          return null;
        case AskedQuestionMark(:final id, :final expiresAt):
          final latest = message.sentAt.add(_maxAge);
          final closesAt = expiresAt.isBefore(latest) ? expiresAt : latest;
          if (!now.isBefore(closesAt)) return null;
          return OpenQuestion(
            eventId: message.eventId,
            questionId: id,
            closesAt: closesAt,
          );
      }
    }
    return null;
  }
}
