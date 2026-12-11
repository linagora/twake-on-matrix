/// The answer of the user to the measurement, kept in the account data
/// `app.twake.chat.analytics_consent`: shared with the web client.
class AnalyticsConsent {
  const AnalyticsConsent({required this.granted, required this.at});

  final bool granted;
  final DateTime at;
}
