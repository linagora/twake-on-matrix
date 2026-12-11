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
    final decisive = newestFirst
        .where((message) => _isDecisive(message, ownUserId, askerIds))
        .firstOrNull;
    if (decisive == null || decisive.senderId == ownUserId) return null;
    return _openQuestion(decisive, now);
  }

  bool _isDecisive(
    QuestionMessage message,
    String ownUserId,
    Set<String> askerIds,
  ) {
    if (message.senderId == ownUserId) return message.isSent;
    return !message.isInThread &&
        askerIds.contains(message.senderId) &&
        message.mark is! NoQuestionMark;
  }

  OpenQuestion? _openQuestion(QuestionMessage message, DateTime now) {
    if (message.mark case AskedQuestionMark(:final id, :final expiresAt)) {
      final latest = message.sentAt.add(_maxAge);
      final closesAt = expiresAt.isBefore(latest) ? expiresAt : latest;
      if (!now.isBefore(closesAt)) return null;
      return OpenQuestion(
        eventId: message.eventId,
        questionId: id,
        closesAt: closesAt,
      );
    }
    return null;
  }
}
