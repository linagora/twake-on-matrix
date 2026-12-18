sealed class MoveToThreadException implements Exception {
  const MoveToThreadException(this.eventId);

  final String eventId;
}

class MoveToThreadNotAllowedException extends MoveToThreadException {
  const MoveToThreadNotAllowedException(super.eventId);

  @override
  String toString() => 'MoveToThreadNotAllowedException($eventId)';
}

class MoveToThreadNoTargetException extends MoveToThreadException {
  const MoveToThreadNoTargetException(super.eventId);

  @override
  String toString() => 'MoveToThreadNoTargetException($eventId)';
}

class MoveToThreadSendFailedException extends MoveToThreadException {
  const MoveToThreadSendFailedException(super.eventId);

  @override
  String toString() => 'MoveToThreadSendFailedException($eventId)';
}

class MoveToThreadOriginalKeptException extends MoveToThreadException {
  const MoveToThreadOriginalKeptException(super.eventId, this.threadRootId);

  final String threadRootId;

  @override
  String toString() =>
      'MoveToThreadOriginalKeptException($eventId, $threadRootId)';
}
