abstract class DeleteGroupDatasource {
  bool canDelete(String roomId);

  Stream<bool> watchCanDelete(String roomId);

  Future<void> close(String roomId);

  Future<List<String>> fetchOtherMemberIds(String roomId);

  Future<void> kick({required String roomId, required String userId});

  Future<void> leaveAndForget(String roomId);
}
