import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ScheduledMessageErrorText {
  const ScheduledMessageErrorText();

  String of(L10n l10n, ScheduledMessageException error) => switch (error) {
    ScheduledMessageTimeInPast() => l10n.scheduleErrorTimeInPast,
    ScheduledMessageDelayTooLong() => l10n.scheduleErrorDelayTooLong,
    ScheduledMessageLimitReached() => l10n.scheduleErrorLimitReached,
    ScheduledMessageTextTooLong() => l10n.scheduleErrorTextTooLong,
    ScheduledMessageRoomEncrypted() => l10n.scheduleErrorEncrypted,
    ScheduledMessagesUnsupported() => l10n.scheduleErrorUnsupported,
    _ => l10n.scheduleErrorGeneric,
  };
}
