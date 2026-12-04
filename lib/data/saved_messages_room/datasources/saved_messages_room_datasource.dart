abstract class SavedMessagesRoomDatasource {
  Stream<String?> watchRoomId();

  Future<String?> readRoomId();

  Future<bool> isUsable(String roomId);

  Future<String> createRoom({required String name});

  Future<void> storeRoomId(String roomId);

  Future<void> discardRoom(String roomId);
}
