class StoreUpdate {
  const StoreUpdate({required this.version, required this.openStore});

  final String version;
  final Future<void> Function() openStore;
}
