abstract class SavedMessagesRoomRepository {
  /// The room id this device last synced, null when none is stored.
  Stream<String?> watchRoomId();

  /// The room id stored on the server, not the synced copy.
  Future<String?> fetchRoomId();

  /// Whether the user is still joined to [roomId]. A room joined on the
  /// server but not synced yet is waited for, up to a timeout.
  Future<bool> isUsable(String roomId);

  Future<String> createRoom({required String name});

  Future<void> saveRoomId(String roomId);

  /// Leaves and forgets a room this device created but did not keep. Never
  /// throws: a failure is logged.
  Future<void> discardRoom(String roomId);
}
