import 'package:twake_chat/domain/analytics/analytics_event.dart';

abstract interface class AnalyticsSender {
  /// Sends one batch of the [visit]. A failure is the caller's to ignore: the
  /// batch is lost. [isStillAllowed] is asked last, before anything leaves the
  /// device: a no said meanwhile means nothing is posted.
  Future<void> send(
    List<AnalyticsEvent> events, {
    required String visit,
    required bool Function() isStillAllowed,
  });
}
