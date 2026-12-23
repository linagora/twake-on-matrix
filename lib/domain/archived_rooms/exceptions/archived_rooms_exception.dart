sealed class ArchivedRoomsException implements Exception {
  const ArchivedRoomsException();
}

class ArchivedRoomsNoAccountException extends ArchivedRoomsException {
  const ArchivedRoomsNoAccountException();
}

class ArchivedRoomInvitationRequiredException extends ArchivedRoomsException {
  const ArchivedRoomInvitationRequiredException();
}

class ArchivedRoomNotSyncedException extends ArchivedRoomsException {
  const ArchivedRoomNotSyncedException();
}

class ArchivedRoomActionFailedException extends ArchivedRoomsException {
  const ArchivedRoomActionFailedException({required this.cause});

  final Exception cause;
}
