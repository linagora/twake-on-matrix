sealed class RoomMembersException implements Exception {
  const RoomMembersException();
}

final class RoomMembersPermissionDeniedException extends RoomMembersException {
  const RoomMembersPermissionDeniedException();
}

final class RoomMembersFailedException extends RoomMembersException {
  const RoomMembersFailedException(this.message);

  final String message;

  @override
  String toString() => message;
}

final class RoomMembersNotBannedException extends RoomMembersException {
  const RoomMembersNotBannedException(this.userIds);

  final List<String> userIds;
}
