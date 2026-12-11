import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';

class LiftExpiredMutesUseCase {
  const LiftExpiredMutesUseCase(this._repository);

  final TimedMuteRepository _repository;

  Future<List<String>> execute(DateTime now) async {
    final lifted = <String>[];
    for (final roomId in _repository.muteEnds().keys.toList()) {
      // Read again: another client may have renewed it meanwhile.
      final end = _repository.muteEnds()[roomId];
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
