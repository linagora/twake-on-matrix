import 'package:twake_chat/domain/room_notifications/exceptions/expired_mutes_not_lifted_exception.dart';
import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';

class LiftExpiredMutesUseCase {
  const LiftExpiredMutesUseCase(this._repository);

  final TimedMuteRepository _repository;

  /// Throws [ExpiredMutesNotLiftedException] once every other room is lifted.
  Future<List<String>> execute(
    DateTime now, {
    Set<String> skipping = const {},
  }) async {
    final lifted = <String>[];
    final failures = <String, Object>{};
    for (final roomId in _expiredRooms(now, skipping)) {
      try {
        // One at a time with the ends the user clears by changing a level.
        if (await _repository.exclusively(() => _lift(roomId, now))) {
          lifted.add(roomId);
        }
      } on Exception catch (e) {
        // The end stays, so a later sync tries this room again.
        failures[roomId] = e;
      }
    }
    if (failures.isNotEmpty) throw ExpiredMutesNotLiftedException(failures);
    return lifted;
  }

  List<String> _expiredRooms(DateTime now, Set<String> skipping) => [
    for (final MapEntry(key: roomId, value: end)
        in _repository.muteEnds().entries)
      if (!end.isAfter(now) && !skipping.contains(roomId)) roomId,
  ];

  Future<bool> _lift(String roomId, DateTime now) async {
    // Read again: another client may have renewed or cleared it meanwhile.
    final end = await _repository.muteEndOf(roomId);
    if (end == null || end.isAfter(now)) return false;
    await _repository.notifyEveryMessage(roomId);
    return _repository.dropMuteEnd(roomId, endingAt: end);
  }
}
