import 'package:twake_chat/domain/analytics/analytics_event.dart';

abstract interface class AnalyticsSender {
  Future<void> send(
    List<AnalyticsEvent> events, {
    required String visit,
    required bool Function() isStillAllowed,
  });
}
