abstract interface class PrivateReceiptsSource {
  Stream<bool> watch();

  Future<void> save({required bool enabled});
}
