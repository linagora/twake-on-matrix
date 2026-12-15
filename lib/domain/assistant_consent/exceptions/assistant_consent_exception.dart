sealed class AssistantConsentException implements Exception {
  const AssistantConsentException();
}

final class AssistantConsentRoomNotFound extends AssistantConsentException {
  const AssistantConsentRoomNotFound();
}

final class AssistantConsentAnswerForbidden extends AssistantConsentException {
  const AssistantConsentAnswerForbidden();
}

final class AssistantConsentAnswerFailed extends AssistantConsentException {
  const AssistantConsentAnswerFailed();
}
