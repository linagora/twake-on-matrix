import 'package:freezed_annotation/freezed_annotation.dart';

part 'timeline_jump_candidate.freezed.dart';

@freezed
abstract class TimelineJumpCandidate with _$TimelineJumpCandidate {
  const factory TimelineJumpCandidate({
    required String eventId,
    required DateTime originServerTs,
    required bool isVisible,
  }) = _TimelineJumpCandidate;
}
