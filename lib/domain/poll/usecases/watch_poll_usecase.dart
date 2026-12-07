import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/policy/poll_tally.dart';
import 'package:twake_chat/domain/poll/sources/poll_source.dart';

class WatchPollUseCase {
  const WatchPollUseCase({required PollSource source, required PollTally tally})
    : _source = source,
      _tally = tally;

  final PollSource _source;
  final PollTally _tally;

  Stream<Poll> execute(PollRef pollRef) =>
      _source.watchPoll(pollRef).map(_tally.read);
}
