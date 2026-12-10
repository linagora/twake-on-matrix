/// The visit the device is in: a random id, and when its last event was.
class AnalyticsVisit {
  const AnalyticsVisit({required this.id, required this.lastAt});

  final String id;
  final DateTime lastAt;
}

/// What the measurement keeps on the device, never in the account data: the
/// visit in progress and the ISO week of the last settings snapshot.
abstract interface class AnalyticsDeviceStore {
  Future<AnalyticsVisit?> readVisit();

  Future<void> writeVisit(AnalyticsVisit visit);

  Future<void> forgetVisit();

  /// The ISO week (`2026-W50`) the settings were last told.
  Future<String?> readSnapshotWeek();

  Future<void> writeSnapshotWeek(String week);
}
