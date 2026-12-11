import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/poll/entities/poll_response.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';

part 'poll_snapshot.freezed.dart';

@freezed
abstract class PollSnapshot with _$PollSnapshot {
  const factory PollSnapshot({
    required PollStart start,
    required List<PollResponse> responses,
    required List<DateTime> validEndTimes,
    required String userId,
    required bool userMayRespond,
    required bool userMayEnd,
    required PollVotesLoad votesLoad,
  }) = _PollSnapshot;
}
