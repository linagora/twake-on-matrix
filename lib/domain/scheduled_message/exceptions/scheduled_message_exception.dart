sealed class ScheduledMessageException implements Exception {
  const ScheduledMessageException();
}

final class ScheduledMessagesUnsupported extends ScheduledMessageException {
  const ScheduledMessagesUnsupported();
}

final class ScheduledMessageRoomNotFound extends ScheduledMessageException {
  const ScheduledMessageRoomNotFound();
}

final class ScheduledMessageRoomEncrypted extends ScheduledMessageException {
  const ScheduledMessageRoomEncrypted();
}

final class ScheduledMessageTextEmpty extends ScheduledMessageException {
  const ScheduledMessageTextEmpty();
}

final class ScheduledMessageTextTooLong extends ScheduledMessageException {
  const ScheduledMessageTextTooLong();
}

final class ScheduledMessageCommandNotSupported
    extends ScheduledMessageException {
  const ScheduledMessageCommandNotSupported();
}

final class ScheduledMessageThreadNotSupported
    extends ScheduledMessageException {
  const ScheduledMessageThreadNotSupported();
}

final class ScheduledMessageTimeInPast extends ScheduledMessageException {
  const ScheduledMessageTimeInPast();
}

final class ScheduledMessageDelayTooLong extends ScheduledMessageException {
  const ScheduledMessageDelayTooLong({this.maxDelay});

  final Duration? maxDelay;
}

final class ScheduledMessageLimitReached extends ScheduledMessageException {
  const ScheduledMessageLimitReached();
}

final class ScheduledMessageNotFound extends ScheduledMessageException {
  const ScheduledMessageNotFound();
}

final class ScheduledMessageRequestFailed extends ScheduledMessageException {
  const ScheduledMessageRequestFailed();
}
