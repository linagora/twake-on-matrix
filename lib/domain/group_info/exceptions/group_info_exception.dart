sealed class GroupInfoException implements Exception {
  const GroupInfoException(this.cause);

  final Object cause;

  @override
  String toString() => cause.toString();
}

final class SaveGroupInfoException extends GroupInfoException {
  const SaveGroupInfoException(super.cause);
}

final class EnableGroupEncryptionException extends GroupInfoException {
  const EnableGroupEncryptionException(super.cause);
}

final class PendingScheduledMessagesException extends GroupInfoException {
  const PendingScheduledMessagesException()
    : super('Scheduled messages are pending');
}

final class InvalidGroupNameException extends GroupInfoException {
  const InvalidGroupNameException(super.cause);
}
