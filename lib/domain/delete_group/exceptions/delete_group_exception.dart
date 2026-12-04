sealed class DeleteGroupException implements Exception {
  const DeleteGroupException();
}

final class DeleteGroupPermissionDeniedException extends DeleteGroupException {
  const DeleteGroupPermissionDeniedException();
}

final class DeleteGroupFailedException extends DeleteGroupException {
  const DeleteGroupFailedException(this.message);

  final String message;

  @override
  String toString() => message;
}

final class DeleteGroupMembersNotRemovedException extends DeleteGroupException {
  const DeleteGroupMembersNotRemovedException(this.userIds);

  final List<String> userIds;
}
