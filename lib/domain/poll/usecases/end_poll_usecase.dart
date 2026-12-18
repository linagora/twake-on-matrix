import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/sources/poll_source.dart';

class EndPollUseCase {
  const EndPollUseCase({required PollSource source}) : _source = source;

  final PollSource _source;

  Future<void> execute(PollRef pollRef, Poll poll) async {
    if (!poll.canEnd) return;
    await _source.end(pollRef);
  }
}
