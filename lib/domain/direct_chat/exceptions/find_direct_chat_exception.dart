/// Inviting the other person back failed before the server answered.
class InviteBackFailedException implements Exception {
  const InviteBackFailedException(this.cause);

  final Object cause;

  @override
  String toString() => 'InviteBackFailedException: $cause';
}
