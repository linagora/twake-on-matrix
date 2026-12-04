abstract class SavedMessagesRoomDatasource {
  Stream<String?> watchRoomId();

  Future<String?> fetchRoomId();

  Future<bool> isUsable(String roomId);

  Future<String> createRoom({required String name});

  Future<void> saveRoomId(String roomId);

  Future<void> discardRoom(String roomId);
}
