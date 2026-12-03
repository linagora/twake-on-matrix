import 'package:twake_chat/domain/poll/entities/poll_ref.dart';

sealed class PollException implements Exception {
  const PollException();
}

final class PollNotFound extends PollException {
  const PollNotFound(this.poll);

  final PollRef poll;
}

final class PollStartFailed extends PollException {
  const PollStartFailed(this.roomId);

  final String roomId;
}

final class PollVoteFailed extends PollException {
  const PollVoteFailed(this.poll);

  final PollRef poll;
}

final class PollEndFailed extends PollException {
  const PollEndFailed(this.poll);

  final PollRef poll;
}
