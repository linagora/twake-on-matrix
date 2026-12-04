abstract class SavedMessagesRoomRepository {
  /// The room id this device last synced, null when none is stored.
  Stream<String?> watchRoomId();

  /// The room id stored on the server, not the synced copy.
  Future<String?> readRoomId();

  /// Whether the user is still joined to [roomId], once it is in the sync.
  Future<bool> isUsable(String roomId);

  Future<String> createRoom({required String name});

  Future<void> storeRoomId(String roomId);

  /// Leaves and forgets a room this device created but did not keep.
  Future<void> discardRoom(String roomId);
}
