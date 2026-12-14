import 'package:twake_chat/domain/analytics/analytics_consent.dart';

abstract interface class AnalyticsConsentStore {
  /// Null while the user has not answered.
  Future<AnalyticsConsent?> read();

  /// One event each time another device may have changed the answer.
  Stream<void> get changes;

  Future<void> write(AnalyticsConsent consent);
}
