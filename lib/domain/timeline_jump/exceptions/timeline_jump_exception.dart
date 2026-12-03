sealed class TimelineJumpException implements Exception {
  const TimelineJumpException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'TimelineJumpException: $message ($cause)';
}

class TimelineJumpNoClientException extends TimelineJumpException {
  const TimelineJumpNoClientException() : super('No signed-in account');
}

class TimelineJumpNoEventException extends TimelineJumpException {
  const TimelineJumpNoEventException({required this.roomId})
    : super('No event on or after the date');

  final String roomId;
}

class TimelineJumpFailedException extends TimelineJumpException {
  const TimelineJumpFailedException({
    required this.roomId,
    required Object super.cause,
  }) : super('Failed to find the event at the date');

  final String roomId;
}
