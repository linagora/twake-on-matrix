sealed class SeenByException implements Exception {
  const SeenByException();
}

final class SeenByRoomNotFoundException extends SeenByException {
  const SeenByRoomNotFoundException(this.roomId);

  final String roomId;

  @override
  String toString() => 'SeenByRoomNotFoundException($roomId)';
}
