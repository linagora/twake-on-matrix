import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ScheduledMessageErrorText {
  const ScheduledMessageErrorText();

  String of(L10n l10n, ScheduledMessageException error) => _text(
    l10n,
    error,
    notFound: l10n.scheduleErrorGeneric,
    requestFailed: l10n.scheduleErrorGeneric,
  );

  String ofAction(L10n l10n, ScheduledMessageException error) => _text(
    l10n,
    error,
    notFound: l10n.scheduledAlreadyGone,
    requestFailed: l10n.scheduledActionFailed,
  );

  String _text(
    L10n l10n,
    ScheduledMessageException error, {
    required String notFound,
    required String requestFailed,
  }) => switch (error) {
    ScheduledMessageNotFound() => notFound,
    ScheduledMessageRequestFailed() => requestFailed,
    ScheduledMessageTimeInPast() => l10n.scheduleErrorTimeInPast,
    ScheduledMessageDelayTooLong(:final maxDelay) =>
      maxDelay == null
          ? l10n.scheduleErrorDelayTooLong
          : l10n.scheduleErrorDelayTooLongMax(_length(l10n, maxDelay)),
    ScheduledMessageLimitReached() => l10n.scheduleErrorLimitReached,
    ScheduledMessageTextTooLong() => l10n.scheduleErrorTextTooLong,
    ScheduledMessageRoomEncrypted() => l10n.scheduleErrorEncrypted,
    ScheduledMessagesUnsupported() => l10n.scheduleErrorUnsupported,
    ScheduledMessageRoomNotFound() ||
    ScheduledMessageTextEmpty() ||
    ScheduledMessageCommandNotSupported() ||
    ScheduledMessageThreadNotSupported() => l10n.scheduleErrorGeneric,
  };

  String _length(L10n l10n, Duration duration) {
    final seconds = duration.inSeconds.remainder(60);
    final parts = [
      if (duration.inHours > 0) l10n.durationHoursShort(duration.inHours),
      if (duration.inMinutes.remainder(60) > 0)
        l10n.durationMinutesShort(duration.inMinutes.remainder(60)),
      if (seconds > 0) l10n.durationSecondsShort(seconds),
    ];
    return parts.isEmpty ? l10n.durationSecondsShort(0) : parts.join(' ');
  }
}
