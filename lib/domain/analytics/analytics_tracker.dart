abstract interface class AnalyticsTracker {
  void track(String name, [Map<String, Object?> properties = const {}]);
}

class NoAnalyticsTracker implements AnalyticsTracker {
  const NoAnalyticsTracker();

  @override
  void track(String name, [Map<String, Object?> properties = const {}]) {}
}
