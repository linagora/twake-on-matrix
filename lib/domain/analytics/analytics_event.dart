class AnalyticsEvent {
  const AnalyticsEvent({
    required this.name,
    this.properties = const {},
    required this.at,
  });

  final String name;
  final Map<String, Object?> properties;
  final DateTime at;
}
