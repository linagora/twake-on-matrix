abstract interface class ArchivedRoomJoiner {
  Future<void> join(String roomId);

  Future<void> removeRecord(String roomId);

  Future<void> waitForJoin(String roomId);
}
