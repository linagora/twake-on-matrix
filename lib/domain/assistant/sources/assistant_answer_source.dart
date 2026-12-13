abstract interface class AssistantAnswerSource {
  Future<void> send({
    required String roomId,
    required String text,
    required String transactionId,
  });
}
