abstract class RoomMembersRepository {
  Future<void> setPowerLevel({
    required String roomId,
    required String userId,
    required int powerLevel,
  });

  Future<void> banMembers({
    required String roomId,
    required List<String> userIds,
  });

  Future<void> removeMember({required String roomId, required String userId});

  /// Whether the current user may ban or unban [userId] in [roomId].
  bool canBan({required String roomId, required String userId});

  Future<void> unbanMember({required String roomId, required String userId});

  /// Gives [userId] the current user's power level and drops the current user
  /// to the room default, in one power levels event.
  Future<void> transferOwnership({
    required String roomId,
    required String userId,
  });
}
