abstract interface class DoNotDisturbPublishSource {
  Stream<void> watchDoNotDisturbRule();

  Future<void> publishDoNotDisturb();
}
