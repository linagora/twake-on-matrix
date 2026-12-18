class StoreRelease {
  const StoreRelease({required this.version, this.minimumOsVersion});

  final String version;

  /// The oldest OS the store build installs on, when the store says it.
  final String? minimumOsVersion;
}
