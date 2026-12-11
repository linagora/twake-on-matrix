import 'package:twake_chat/domain/analytics/analytics_consent.dart';

abstract interface class AnalyticsConsentStore {
  /// Null while the user has not answered.
  Future<AnalyticsConsent?> read();

  Future<void> write(AnalyticsConsent consent);
}
