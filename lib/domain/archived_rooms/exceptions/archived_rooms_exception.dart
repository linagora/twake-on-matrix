sealed class ArchivedRoomsException implements Exception {
  const ArchivedRoomsException();
}

class ArchivedRoomsNoAccountException extends ArchivedRoomsException {
  const ArchivedRoomsNoAccountException();
}

class ArchivedRoomActionFailedException extends ArchivedRoomsException {
  const ArchivedRoomActionFailedException({required this.cause});

  final Exception cause;
}
