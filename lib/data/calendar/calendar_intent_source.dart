import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/data/calendar/calendar_intent_source_impl.dart';
import 'package:twake_chat/data/drive/sources/workplace_token_exchange.provider.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';

/// A Calendar `CREATE io.cozy.calendar.events` intent opened on the workplace.
class CalendarIntent {
  const CalendarIntent({
    required this.intentId,
    required this.href,
    required this.client,
  });

  final String intentId;

  /// The Calendar service page. Carries a session code: never log it whole.
  final Uri href;

  /// The origin the service expects the ack to come from.
  final String client;
}

/// Why the Calendar intent could not be created.
sealed class CalendarIntentFailure implements Exception {
  const CalendarIntentFailure();

  String get reason;
}

/// The workplace could not be reached or refused the session.
final class CalendarWorkplaceUnavailable extends CalendarIntentFailure {
  const CalendarWorkplaceUnavailable();

  @override
  String get reason => 'Workplace unavailable';
}

/// The workplace answered, but no app serves the Calendar intent.
final class CalendarServiceMissing extends CalendarIntentFailure {
  const CalendarServiceMissing();

  @override
  String get reason => 'Calendar service not registered on workplace';
}

/// Any other failure (network, server, unreadable answer).
final class CalendarIntentFailed extends CalendarIntentFailure {
  const CalendarIntentFailed();

  @override
  String get reason => 'Calendar intent failed';
}

abstract interface class CalendarIntentSource {
  /// Throws a [CalendarIntentFailure].
  Future<CalendarIntent> createEventIntent({
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
    required List<String> attendees,
  });
}

abstract final class CalendarIntentProviders {
  static final source = Provider<CalendarIntentSource>(
    (ref) => CalendarIntentSourceImpl(
      exchange: ref.watch(workplaceTokenExchangeProvider),
    ),
  );
}
