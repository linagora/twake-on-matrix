sealed class UnblockUserException implements Exception {
  const UnblockUserException();
}

/// The user id is not a valid Matrix ID.
class UnblockUserInvalidIdException extends UnblockUserException {
  const UnblockUserInvalidIdException();
}

/// The user is not in the ignore list, for instance after they were unblocked
/// from another device.
class UnblockUserNotBlockedException extends UnblockUserException {
  const UnblockUserNotBlockedException();
}

/// The server forbids changing the ignore list.
class UnblockUserForbiddenException extends UnblockUserException {
  const UnblockUserForbiddenException();
}

/// Any other failure while saving the ignore list.
class UnblockUserFailedException extends UnblockUserException {
  const UnblockUserFailedException(this.cause);

  final Object cause;

  @override
  String toString() => 'UnblockUserFailedException: $cause';
}
