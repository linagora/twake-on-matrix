import 'package:freezed_annotation/freezed_annotation.dart';

part 'timeline_jump_hit.freezed.dart';

@freezed
abstract class TimelineJumpHit with _$TimelineJumpHit {
  const factory TimelineJumpHit({
    required String eventId,
    required DateTime originServerTs,
  }) = _TimelineJumpHit;
}
