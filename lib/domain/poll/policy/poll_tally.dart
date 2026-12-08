import 'dart:math';

import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_option.dart';
import 'package:twake_chat/domain/poll/entities/poll_option_result.dart';
import 'package:twake_chat/domain/poll/entities/poll_response.dart';
import 'package:twake_chat/domain/poll/entities/poll_snapshot.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';

class PollTally {
  const PollTally();

  Poll read(PollSnapshot snapshot) {
    final start = snapshot.start;
    final endedAt = _endOf(snapshot.validEndTimes);
    final count = _count(
      _lastResponses(snapshot.responses, endedAt),
      {for (final option in start.options) option.id},
      start.maxSelections,
      snapshot.userId,
    );
    final isOpen = endedAt == null;
    final mayAct = isOpen && snapshot.votesLoad == PollVotesLoad.complete;
    return Poll(
      question: start.question,
      options: _results(start.options, count.votes),
      maxSelections: start.maxSelections,
      isDisclosed: start.isDisclosed,
      isEnded: !isOpen,
      totalVotes: count.total,
      ownOptionIds: count.own,
      canVote: mayAct && snapshot.userMayRespond,
      canEnd:
          mayAct &&
          snapshot.userMayRespond &&
          start.creatorId == snapshot.userId,
      votesLoad: snapshot.votesLoad,
    );
  }

  ({Map<String, int> votes, int total, List<String> own}) _count(
    Iterable<PollResponse> responses,
    Set<String> known,
    int maxSelections,
    String userId,
  ) {
    final votes = <String, int>{};
    var total = 0;
    var own = const <String>[];
    for (final response in responses) {
      final chosen = _validChoice(response, known, maxSelections);
      if (chosen.isEmpty) continue;
      total++;
      for (final id in chosen) {
        votes.update(id, (count) => count + 1, ifAbsent: () => 1);
      }
      if (response.senderId == userId) own = chosen;
    }
    return (votes: votes, total: total, own: own);
  }

  List<String> _validChoice(
    PollResponse response,
    Set<String> known,
    int maxSelections,
  ) {
    final chosen = response.optionIds.take(max(1, maxSelections));
    return chosen.every(known.contains) ? chosen.toSet().toList() : const [];
  }

  List<PollOptionResult> _results(
    List<PollOption> options,
    Map<String, int> votes,
  ) => [
    for (final option in options)
      PollOptionResult(
        id: option.id,
        text: option.text,
        votes: votes[option.id] ?? 0,
      ),
  ];

  DateTime? _endOf(List<DateTime> validEndTimes) => validEndTimes.isEmpty
      ? null
      : validEndTimes.reduce((a, b) => a.isBefore(b) ? a : b);

  Iterable<PollResponse> _lastResponses(
    List<PollResponse> responses,
    DateTime? endedAt,
  ) {
    final last = <String, PollResponse>{};
    for (final response in responses) {
      if (endedAt != null && response.sentAt.isAfter(endedAt)) continue;
      final kept = last[response.senderId];
      if (kept == null || !response.sentAt.isBefore(kept.sentAt)) {
        last[response.senderId] = response;
      }
    }
    return last.values;
  }
}
