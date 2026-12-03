import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_source.provider.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/policy/poll_choice.dart';
import 'package:twake_chat/domain/poll/policy/poll_tally.dart';

part 'poll_controller.g.dart';

@riverpod
class PollController extends _$PollController {
  static const _tally = PollTally();
  static const _choice = PollChoice();

  @override
  Stream<Poll> build(PollRef pollRef) =>
      ref.watch(pollSourceProvider).watchPoll(pollRef).map(_tally.read);

  Future<void> choose(String optionId) async {
    final poll = state.value;
    if (poll == null) return;
    final optionIds = _choice.next(poll, optionId);
    if (optionIds == null) return;
    await ref.read(pollSourceProvider).vote(pollRef, optionIds);
  }

  Future<void> end() async {
    final poll = state.value;
    if (poll == null || !poll.canEnd) return;
    await ref.read(pollSourceProvider).end(pollRef);
  }
}
