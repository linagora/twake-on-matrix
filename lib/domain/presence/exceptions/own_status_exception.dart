sealed class OwnStatusException implements Exception {
  const OwnStatusException(this.cause);

  final Object cause;
}

final class OwnStatusReadException extends OwnStatusException {
  const OwnStatusReadException(super.cause);

  @override
  String toString() => 'OwnStatusReadException: $cause';
}

final class DoNotDisturbRuleException extends OwnStatusException {
  const DoNotDisturbRuleException(super.cause);

  @override
  String toString() => 'DoNotDisturbRuleException: $cause';
}

final class OwnStatusPublishException extends OwnStatusException {
  const OwnStatusPublishException(super.cause);

  @override
  String toString() => 'OwnStatusPublishException: $cause';
}

final class OwnStatusSaveException extends OwnStatusException {
  const OwnStatusSaveException(super.cause);

  @override
  String toString() => 'OwnStatusSaveException: $cause';
}
