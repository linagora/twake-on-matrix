import 'package:twake_chat/domain/analytics/analytics_consent.dart';

abstract interface class AnalyticsConsentStore {
  Future<AnalyticsConsent?> read();

  Stream<void> get changes;

  Future<void> write(AnalyticsConsent consent);
}
