abstract interface class GifAutoplaySettingSource {
  /// The choice saved for the account, null while it has none.
  Stream<bool?> watch();

  Future<void> save({required bool enabled});
}
