abstract class OwnPresenceDatasource {
  Future<void> publishDoNotDisturb();

  Future<void> publishStatusMessage(String statusMessage);
}
