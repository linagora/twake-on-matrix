class InstalledApp {
  const InstalledApp({
    required this.version,
    required this.osVersion,
    required this.isFromStore,
  });

  final String version;
  final String osVersion;

  /// Installed by the store the update would come from (not a GitHub APK, a
  /// TestFlight build or a simulator).
  final bool isFromStore;
}
