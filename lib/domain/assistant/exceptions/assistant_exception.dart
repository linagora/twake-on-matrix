sealed class AssistantException implements Exception {
  const AssistantException();
}

final class AssistantUnavailable extends AssistantException {
  const AssistantUnavailable();
}

final class AssistantAnswerNotSent extends AssistantException {
  const AssistantAnswerNotSent();
}
