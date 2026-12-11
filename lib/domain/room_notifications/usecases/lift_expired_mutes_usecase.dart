import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';

class LiftExpiredMutesUseCase {
  const LiftExpiredMutesUseCase(this._repository);

  final TimedMuteRepository _repository;

  Future<List<String>> execute(DateTime now) async {
    final lifted = <String>[];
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
      } on Exception {
        // The end stays, so the next sync tries this room again.
        continue;
      }
    }
    return lifted;
  }
}
