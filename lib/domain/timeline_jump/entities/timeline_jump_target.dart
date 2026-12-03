import 'package:freezed_annotation/freezed_annotation.dart';

part 'timeline_jump_target.freezed.dart';

@freezed
sealed class TimelineJumpTarget with _$TimelineJumpTarget {
  const factory TimelineJumpTarget.start() = TimelineJumpToStart;

  const factory TimelineJumpTarget.day(DateTime day) = TimelineJumpToDay;
}
