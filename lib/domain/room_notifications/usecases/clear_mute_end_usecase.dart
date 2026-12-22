import 'package:twake_chat/domain/room_notifications/repositories/timed_mute_repository.dart';

class ClearMuteEndUseCase {
  const ClearMuteEndUseCase(this._repository);

  final TimedMuteRepository _repository;

  Future<void> execute(String roomId) =>
      _repository.exclusively(() => _repository.dropMuteEnd(roomId));
}
