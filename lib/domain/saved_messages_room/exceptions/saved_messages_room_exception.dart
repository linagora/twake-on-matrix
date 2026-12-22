sealed class SavedMessagesRoomException implements Exception {
  const SavedMessagesRoomException();
}

class SavedMessagesRoomNoAccountException extends SavedMessagesRoomException {
  const SavedMessagesRoomNoAccountException();
}

class SavedMessagesRoomFailedException extends SavedMessagesRoomException {
  const SavedMessagesRoomFailedException(this.cause);

  final Object cause;

  @override
  String toString() => 'SavedMessagesRoomFailedException: $cause';
}
