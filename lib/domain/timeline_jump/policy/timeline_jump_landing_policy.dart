import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_candidate.dart';

class TimelineJumpLandingPolicy {
  const TimelineJumpLandingPolicy();

  String? landingEventId({
    required List<TimelineJumpCandidate> candidates,
    required DateTime from,
  }) {
    final visible = candidates.where((candidate) => candidate.isVisible);
    final onOrAfter = visible.where(
      (candidate) => !candidate.originServerTs.isBefore(from),
    );
    if (onOrAfter.isEmpty) return null;
    return onOrAfter.reduce(_earlier).eventId;
  }

  TimelineJumpCandidate _earlier(
    TimelineJumpCandidate kept,
    TimelineJumpCandidate next,
  ) => next.originServerTs.isBefore(kept.originServerTs) ? next : kept;
}
