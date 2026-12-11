abstract class SavedMessagesRoomRepository {
  /// The room id this device last synced, null when none is stored.
  Stream<String?> watchRoomId();

  /// The room id stored on the server, not the synced copy.
  Future<String?> fetchRoomId();

  /// Whether [roomId] is a notes room the user is still joined to. A room
  /// joined on the server but not synced yet is waited for, up to a timeout.
  Future<bool> isUsable(String roomId);

  /// The oldest joined notes room this device holds, made here or elsewhere.
  Future<String?> findOldestRoom();

  Future<String> createRoom({required String name});

  Future<void> saveRoomId(String roomId);

  /// Leaves and forgets a room this device created but did not keep. Never
  /// throws: a failure is logged.
  Future<void> discardRoom(String roomId);

  /// Discards the other notes rooms that hold no message, left by two devices
  /// creating one at once, except the ones created in the last minutes.
  /// Never throws: a failure is logged.
  Future<void> leaveEmptyDuplicates(String keptRoomId);
}
