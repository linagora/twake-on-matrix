sealed class DraftChatRoomResult {
  const DraftChatRoomResult();
}

final class DraftChatRoomCreated extends DraftChatRoomResult {
  const DraftChatRoomCreated(this.roomId);

  final String roomId;
}

final class DraftChatRoomFailed extends DraftChatRoomResult {
  const DraftChatRoomFailed();
}

final class DraftChatRoomUnusable extends DraftChatRoomResult {
  const DraftChatRoomUnusable();
}

final class DraftChatRoomStale extends DraftChatRoomResult {
  const DraftChatRoomStale();
}
