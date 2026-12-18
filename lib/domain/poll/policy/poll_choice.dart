import 'dart:math';

import 'package:twake_chat/domain/poll/entities/poll.dart';

class PollChoice {
  const PollChoice();

  List<String>? next(Poll poll, String optionId) {
    if (!poll.canVote) return null;
    final own = poll.ownOptionIds;
    if (!poll.allowsMultipleAnswers) {
      return own.contains(optionId) ? null : [optionId];
    }
    if (own.contains(optionId)) {
      return [
        for (final id in own)
          if (id != optionId) id,
      ];
    }
    final added = [...own, optionId];
    return added.sublist(max(0, added.length - poll.maxSelections));
  }
}
