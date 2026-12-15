abstract class DeleteGroupRepository {
  /// Whether the current user may remove every other member of [roomId].
  bool canDelete(String roomId);

  Stream<bool> watchCanDelete(String roomId);

  /// Makes [roomId] invite-only and takes it off the public directory.
  Future<void> close(String roomId);

  /// The joined and invited members of [roomId], the current user excluded.
  Future<List<String>> fetchOtherMemberIds(String roomId);

  Future<void> kick({required String roomId, required String userId});

  Future<void> leaveAndForget(String roomId);
}
