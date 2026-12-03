import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/usecases/end_poll_usecase.provider.dart';
import 'package:twake_chat/domain/poll/usecases/vote_poll_usecase.provider.dart';
import 'package:twake_chat/domain/poll/usecases/watch_poll_usecase.provider.dart';

part 'poll_controller.g.dart';

@riverpod
class PollController extends _$PollController {
  @override
  Stream<Poll> build(PollRef pollRef) =>
      ref.watch(watchPollUseCaseProvider).execute(pollRef);

  Future<void> _lastVote = Future.value();

  Future<void> choose(String optionId) {
    final vote = _lastVote.then((_) => _vote(optionId));
    _lastVote = vote.then((_) {}, onError: (Object _) {});
    return vote;
  }

  Future<void> _vote(String optionId) async {
    if (!ref.mounted) return;
    final poll = state.value;
    if (poll == null) return;
    await ref.read(votePollUseCaseProvider).execute(pollRef, poll, optionId);
  }

  Future<void> end() async {
    final poll = state.value;
    if (poll == null) return;
    await ref.read(endPollUseCaseProvider).execute(pollRef, poll);
  }
}
