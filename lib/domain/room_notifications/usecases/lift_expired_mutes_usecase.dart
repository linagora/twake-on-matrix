import 'package:twake_chat/domain/room_notifications/exceptions/expired_mutes_not_lifted_exception.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';

class LiftExpiredMutesUseCase {
  const LiftExpiredMutesUseCase(this._repository);

  final TimedMuteRepository _repository;

  /// Throws [ExpiredMutesNotLiftedException] once every other room is lifted.
  Future<List<String>> execute(DateTime now) async {
    final lifted = <String>[];
    final failures = <String, Object>{};
    final expired = [
      for (final MapEntry(key: roomId, value: end)
          in _repository.muteEnds().entries)
        if (!end.isAfter(now)) roomId,
    ];
    for (final roomId in expired) {
      // Read again: another client may have renewed it meanwhile.
      final end = _repository.muteEndOf(roomId);
      if (end == null || end.isAfter(now)) continue;
      try {
        await _repository.notifyEveryMessage(roomId);
        await _repository.dropMuteEnd(roomId, endingAt: end);
        lifted.add(roomId);
      } on Exception catch (e) {
        // The end stays, so a later sync tries this room again.
        failures[roomId] = e;
      }
    }
    if (failures.isNotEmpty) throw ExpiredMutesNotLiftedException(failures);
    return lifted;
  }
}
