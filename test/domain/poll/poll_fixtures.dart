import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_option.dart';
import 'package:twake_chat/domain/poll/entities/poll_option_result.dart';
import 'package:twake_chat/domain/poll/entities/poll_response.dart';
import 'package:twake_chat/domain/poll/entities/poll_snapshot.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';

class PollFixtures {
  const PollFixtures();

  static const alice = '@alice:example.com';
  static const bob = '@bob:example.com';
  static const carol = '@carol:example.com';

  PollStart start({
    int maxSelections = 1,
    bool isDisclosed = true,
    String creatorId = alice,
  }) => PollStart(
    creatorId: creatorId,
    question: 'Lunch?',
    options: const [
      PollOption(id: 'pizza', text: 'Pizza'),
      PollOption(id: 'sushi', text: 'Sushi'),
      PollOption(id: 'salad', text: 'Salad'),
    ],
    maxSelections: maxSelections,
    isDisclosed: isDisclosed,
  );

  PollResponse response(String senderId, List<String> optionIds, int minute) =>
      PollResponse(
        senderId: senderId,
        optionIds: optionIds,
        sentAt: at(minute),
      );

  DateTime at(int minute) => DateTime.utc(2026, 12, 3, 10, minute);

  PollSnapshot snapshot({
    PollStart? start,
    List<PollResponse> responses = const [],
    List<DateTime> validEndTimes = const [],
    String userId = alice,
  }) => PollSnapshot(
    start: start ?? this.start(),
    responses: responses,
    validEndTimes: validEndTimes,
    userId: userId,
    userMayRespond: true,
    userMayEnd: true,
    votesLoad: PollVotesLoad.complete,
  );

  Poll poll({
    List<String> ownOptionIds = const [],
    int maxSelections = 1,
    bool canVote = true,
  }) => Poll(
    question: 'Lunch?',
    options: const [
      PollOptionResult(id: 'pizza', text: 'Pizza', votes: 0),
      PollOptionResult(id: 'sushi', text: 'Sushi', votes: 0),
      PollOptionResult(id: 'salad', text: 'Salad', votes: 0),
    ],
    maxSelections: maxSelections,
    isDisclosed: true,
    isEnded: false,
    totalVotes: 0,
    ownOptionIds: ownOptionIds,
    canVote: canVote,
    canEnd: false,
    votesLoad: PollVotesLoad.complete,
  );

  NewPoll newPoll({String question = 'Lunch?'}) => NewPoll(
    question: question,
    options: const ['Pizza', 'Sushi'],
    maxSelections: 1,
  );
}
