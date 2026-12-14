import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/domain/repository/call/call_repository.dart';

class DeclineCallRingUseCase {
  const DeclineCallRingUseCase(this._repository);

  final CallRepository _repository;

  Future<void> execute(CallRing ring) async {
    // As for a join: a ring declined while the app opens comes before the
    // rooms are read, and its room would look absent.
    await _repository.waitForRooms();
    await _repository.declineRing(ring);
  }
}
