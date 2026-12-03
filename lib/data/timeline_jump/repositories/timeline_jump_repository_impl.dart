import 'package:twake_chat/data/timeline_jump/datasources/timeline_jump_datasource.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_hit.dart';
import 'package:twake_chat/domain/timeline_jump/repositories/timeline_jump_repository.dart';

class TimelineJumpRepositoryImpl implements TimelineJumpRepository {
  const TimelineJumpRepositoryImpl(this._datasource);

  final TimelineJumpDatasource _datasource;

  @override
  Future<TimelineJumpHit> findFirstEventFrom({
    required String roomId,
    required DateTime from,
  }) => _datasource.findFirstEventFrom(roomId: roomId, from: from);
}
