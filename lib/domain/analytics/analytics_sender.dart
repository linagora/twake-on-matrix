import 'package:twake_chat/domain/analytics/analytics_event.dart';

abstract interface class AnalyticsSender {
  /// Sends one batch. A failure is the caller's to ignore: the batch is lost.
  Future<void> send(List<AnalyticsEvent> events);
}
