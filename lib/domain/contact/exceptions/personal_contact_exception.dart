sealed class PersonalContactException implements Exception {
  const PersonalContactException();
}

final class InvalidContactNameException extends PersonalContactException {
  const InvalidContactNameException();
}

final class ContactRenameException extends PersonalContactException {
  const ContactRenameException(this.cause);

  final Exception cause;
}
