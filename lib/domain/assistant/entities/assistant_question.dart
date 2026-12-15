import 'package:freezed_annotation/freezed_annotation.dart';

part 'assistant_question.freezed.dart';

@freezed
sealed class QuestionMark with _$QuestionMark {
  const factory QuestionMark.none() = NoQuestionMark;

  const factory QuestionMark.unreadable() = UnreadableQuestionMark;

  const factory QuestionMark.asked({
    required String id,
    required DateTime expiresAt,
  }) = AskedQuestionMark;
}

@freezed
abstract class QuestionMessage with _$QuestionMessage {
  const factory QuestionMessage({
    required String eventId,
    required String senderId,
    required DateTime sentAt,
    required bool isSent,
    required bool isInThread,
    required QuestionMark mark,
  }) = _QuestionMessage;
}

@freezed
abstract class OpenQuestion with _$OpenQuestion {
  const factory OpenQuestion({
    required String eventId,
    required String questionId,
    required DateTime closesAt,
  }) = _OpenQuestion;
}
