abstract class RoomMembersRepository {
  Future<void> setPowerLevel({
    required String roomId,
    required String userId,
    required int powerLevel,
  });

  Future<void> removeMembers({
    required String roomId,
    required List<String> userIds,
  });

  /// Whether the current user may ban or unban [userId] in [roomId].
  bool canBan({required String roomId, required String userId});

  Future<void> unbanMember({required String roomId, required String userId});
}
