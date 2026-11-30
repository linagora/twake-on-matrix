class OlderChatLinkPolicy {
  const OlderChatLinkPolicy();

  String? olderRoomIdToShow({
    required bool reachedStartOfHistory,
    required Map<String, Object?>? createContent,
    required bool Function(String roomId) isKnownRoom,
  }) {
    if (!reachedStartOfHistory) return null;
    final predecessor = createContent?['predecessor'];
    if (predecessor is! Map) return null;
    final roomId = predecessor['room_id'];
    if (roomId is! String || roomId.isEmpty) return null;
    return isKnownRoom(roomId) ? roomId : null;
  }
}
