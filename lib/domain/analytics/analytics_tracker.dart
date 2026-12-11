abstract interface class AnalyticsTracker {
  void track(String name, [Map<String, Object?> properties = const {}]);
}

/// The tracker of an app with nothing to report to.
class NoAnalyticsTracker implements AnalyticsTracker {
  const NoAnalyticsTracker();

  @override
  void track(String name, [Map<String, Object?> properties = const {}]) {}
}
