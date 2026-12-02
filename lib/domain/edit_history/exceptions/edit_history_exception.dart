sealed class EditHistoryException implements Exception {
  const EditHistoryException();
}

class EditHistoryRoomNotFoundException extends EditHistoryException {
  const EditHistoryRoomNotFoundException(this.roomId);

  final String roomId;

  @override
  String toString() => 'EditHistoryRoomNotFoundException($roomId)';
}

class EditHistoryLoadFailedException extends EditHistoryException {
  const EditHistoryLoadFailedException(this.roomId, this.eventId);

  final String roomId;

  final String eventId;

  @override
  String toString() => 'EditHistoryLoadFailedException($roomId, $eventId)';
}
