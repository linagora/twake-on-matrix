abstract class SavedMessagesRoomDatasource {
  Stream<String?> watchRoomId();

  Future<String?> fetchRoomId();

  Future<bool> isUsable(String roomId);

  Future<String?> findOldestRoom();

  Future<String> createRoom({required String name});

  Future<void> saveRoomId(String roomId);

  Future<void> discardRoom(String roomId);

  Future<void> leaveEmptyDuplicates(String keptRoomId);
}
