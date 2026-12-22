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
    final shown = _lastVote.then((_) => _vote(optionId));
    _lastVote = shown.then((_) {}, onError: (Object _) {});
    return shown.then((vote) => vote.sent);
  }

  Future<({Future<void> sent})> _vote(String optionId) async {
    final poll = ref.mounted ? state.value : null;
    if (poll == null) return (sent: Future<void>.value());
    return ref.read(votePollUseCaseProvider).execute(pollRef, poll, optionId);
  }

  Future<void> end() async {
    final poll = state.value;
    if (poll == null) return;
    final end = await ref.read(endPollUseCaseProvider).execute(pollRef, poll);
    await end.sent;
  }
}
