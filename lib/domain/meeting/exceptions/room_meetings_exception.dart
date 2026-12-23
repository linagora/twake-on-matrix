sealed class RoomMeetingsException implements Exception {
  const RoomMeetingsException();
}

class RoomMeetingsReadException extends RoomMeetingsException {
  const RoomMeetingsReadException(this.cause);

  final Exception cause;
}

class RoomMeetingsLoggedOutException extends RoomMeetingsException {
  const RoomMeetingsLoggedOutException();
}
