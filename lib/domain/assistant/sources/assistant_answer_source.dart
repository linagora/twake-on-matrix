abstract interface class AssistantAnswerSource {
  // Completes once the answer shows; `sent` once the server took it.
  Future<({Future<void> sent})> send({
    required String roomId,
    required String text,
    required String transactionId,
  });
}
