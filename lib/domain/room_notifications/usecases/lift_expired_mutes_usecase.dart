import 'package:twake_chat/domain/room_notifications/exceptions/expired_mutes_not_lifted_exception.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';

class LiftExpiredMutesUseCase {
  const LiftExpiredMutesUseCase(this._repository);

  final TimedMuteRepository _repository;

  /// Throws [ExpiredMutesNotLiftedException] once every other room is lifted.
  Future<List<String>> execute(DateTime now) async {
    final lifted = <String>[];
    final failures = <String, Object>{};
    for (final roomId in _expiredRooms(now)) {
      try {
        if (await _lift(roomId, now)) lifted.add(roomId);
      } on Exception catch (e) {
        // The end stays, so a later sync tries this room again.
        failures[roomId] = e;
      }
    }
    if (failures.isNotEmpty) throw ExpiredMutesNotLiftedException(failures);
    return lifted;
  }

  List<String> _expiredRooms(DateTime now) => [
    for (final MapEntry(key: roomId, value: end)
        in _repository.muteEnds().entries)
      if (!end.isAfter(now)) roomId,
  ];

  Future<bool> _lift(String roomId, DateTime now) async {
    // Read again: another client may have renewed it meanwhile.
    final end = _repository.muteEndOf(roomId);
    if (end == null || end.isAfter(now)) return false;
    await _repository.notifyEveryMessage(roomId);
    await _repository.dropMuteEnd(roomId, endingAt: end);
    return true;
  }
}
