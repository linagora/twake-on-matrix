import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_hit.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_target.dart';
import 'package:twake_chat/domain/timeline_jump/repositories/timeline_jump_repository.dart';

class FindTimelineJumpEventUseCase {
  const FindTimelineJumpEventUseCase(this._repository);

  final TimelineJumpRepository _repository;

  Future<TimelineJumpHit> execute({
    required String roomId,
    required TimelineJumpTarget target,
  }) => _repository.findFirstEventFrom(roomId: roomId, from: _fromOf(target));

  DateTime _fromOf(TimelineJumpTarget target) => switch (target) {
    TimelineJumpToStart() => DateTime.fromMillisecondsSinceEpoch(
      0,
      isUtc: true,
    ),
    TimelineJumpToDay(:final day) => DateTime(day.year, day.month, day.day),
  };
}
