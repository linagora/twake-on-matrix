import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/poll/entities/poll_option_result.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';

part 'poll.freezed.dart';

@freezed
abstract class Poll with _$Poll {
  const Poll._();

  const factory Poll({
    required String question,
    required List<PollOptionResult> options,
    required int maxSelections,
    required bool isDisclosed,
    required bool isEnded,
    required int totalVotes,
    required List<String> ownOptionIds,
    required bool canVote,
    required bool canEnd,
    required PollVotesLoad votesLoad,
  }) = _Poll;

  bool get allowsMultipleAnswers => maxSelections > 1;

  bool get hasAllVotes => votesLoad == PollVotesLoad.complete;

  bool get showsResults => hasAllVotes && (isDisclosed || isEnded);
}
