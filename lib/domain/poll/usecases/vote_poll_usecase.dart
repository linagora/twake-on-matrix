import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/policy/poll_choice.dart';
import 'package:twake_chat/domain/poll/sources/poll_source.dart';

class VotePollUseCase {
  const VotePollUseCase({
    required PollSource source,
    required PollChoice choice,
  }) : _source = source,
       _choice = choice;

  final PollSource _source;
  final PollChoice _choice;

  Future<void> execute(PollRef pollRef, Poll poll, String optionId) async {
    final optionIds = _choice.next(poll, optionId);
    if (optionIds == null) return;
    await _source.vote(pollRef, optionIds);
  }
}
