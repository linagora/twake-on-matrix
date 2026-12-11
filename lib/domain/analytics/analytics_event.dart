/// One thing the user did, as sent to the side service. [properties] hold
/// choices only, never message text, names or ids.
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
