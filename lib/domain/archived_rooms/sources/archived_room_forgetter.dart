abstract interface class ArchivedRoomForgetter {
  Future<void> forget(String roomId);

  Future<void> dropForgotten(String roomId);
}
