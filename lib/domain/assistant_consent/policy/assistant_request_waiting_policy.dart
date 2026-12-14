import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';

class AssistantRequestWaitingPolicy {
  const AssistantRequestWaitingPolicy();

  List<AssistantRequest> requestsWaitingFor(
    AssistantConsent consent,
    String userId,
  ) => consent.requests
      .where(
        (request) =>
            request.requesterId != userId &&
            request.assistantId != userId &&
            !_hasAnswered(consent.answers, request, userId),
      )
      .toList();

  bool _hasAnswered(
    List<AssistantAnswer> answers,
    AssistantRequest request,
    String userId,
  ) => answers.any(
    (answer) =>
        answer.userId == userId &&
        answer.assistantId == request.assistantId &&
        answer.at.isAfter(request.at),
  );
}
