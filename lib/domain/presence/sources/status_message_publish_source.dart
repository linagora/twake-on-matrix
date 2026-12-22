abstract interface class StatusMessagePublishSource {
  Future<void> publishStatusMessage(String statusMessage);
}
