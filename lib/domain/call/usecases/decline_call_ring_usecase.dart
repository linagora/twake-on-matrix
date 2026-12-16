import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/domain/repository/call/call_repository.dart';

class DeclineCallRingUseCase {
  const DeclineCallRingUseCase(this._repository);

  final CallRepository _repository;

  Future<void> execute(CallRing ring) async {
    try {
      await _repository.waitForRooms();
    } on CallAccountDataNotLoadedException {
      // ignore: empty_catches
    }
    await _repository.declineRing(ring);
  }
}
