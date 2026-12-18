/// The homeserver user directory could not be searched.
class PeopleDirectorySearchFailedException implements Exception {
  const PeopleDirectorySearchFailedException(this.cause);

  final Object cause;

  @override
  String toString() => 'PeopleDirectorySearchFailedException: $cause';
}
