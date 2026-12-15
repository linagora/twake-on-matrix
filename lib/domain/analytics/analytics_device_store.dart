class AnalyticsVisit {
  const AnalyticsVisit({required this.id, required this.lastAt});

  final String id;
  final DateTime lastAt;
}

abstract interface class AnalyticsDeviceStore {
  Future<AnalyticsVisit?> readVisit();

  Future<void> writeVisit(AnalyticsVisit visit);

  Future<void> forgetVisit();

  Future<String?> readSnapshotWeek();

  Future<void> writeSnapshotWeek(String week);
}
