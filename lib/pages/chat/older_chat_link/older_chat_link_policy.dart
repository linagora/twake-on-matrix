enum OlderChatOpening { room, archive }

class OlderChatLinkPolicy {
  const OlderChatLinkPolicy();

  String? olderRoomIdToShow({
    required bool isThread,
    required bool? canRequestHistory,
    required Map<String, Object?>? createContent,
    required OlderChatOpening? Function(String roomId) openingOf,
  }) {
    if (isThread || canRequestHistory != false) return null;
    final predecessor = createContent?['predecessor'];
    if (predecessor is! Map) return null;
    final roomId = predecessor['room_id'];
    if (roomId is! String || roomId.isEmpty) return null;
    return openingOf(roomId) == null ? null : roomId;
  }
}
