sealed class FindDirectChatException implements Exception {
  const FindDirectChatException();
}

/// Inviting the other person back failed before the server answered.
class InviteBackFailedException extends FindDirectChatException {
  const InviteBackFailedException(this.cause);

  final Object cause;

  @override
  String toString() => 'InviteBackFailedException: $cause';
}
