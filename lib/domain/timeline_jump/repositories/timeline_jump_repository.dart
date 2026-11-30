import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_hit.dart';

abstract class TimelineJumpRepository {
  Future<TimelineJumpHit> findFirstEventFrom({
    required String roomId,
    required DateTime from,
  });
}
