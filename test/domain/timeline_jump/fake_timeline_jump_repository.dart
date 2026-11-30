import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_hit.dart';
import 'package:twake_chat/domain/timeline_jump/repositories/timeline_jump_repository.dart';

class FakeTimelineJumpRepository implements TimelineJumpRepository {
  FakeTimelineJumpRepository({
    this.eventId = r'$found',
    DateTime? originServerTs,
    this.error,
  }) : originServerTs = originServerTs ?? DateTime(2026, 3, 14, 9);

  final String eventId;
  final DateTime originServerTs;
  final Exception? error;
  final List<({String roomId, DateTime from})> requests = [];

  @override
  Future<TimelineJumpHit> findFirstEventFrom({
    required String roomId,
    required DateTime from,
  }) async {
    requests.add((roomId: roomId, from: from));
    final error = this.error;
    if (error != null) throw error;
    return TimelineJumpHit(eventId: eventId, originServerTs: originServerTs);
  }
}
