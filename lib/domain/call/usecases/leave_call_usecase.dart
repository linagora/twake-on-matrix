import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/repository/call/call_repository.dart';

class LeaveCallUseCase {
  const LeaveCallUseCase(this._repository);

  final CallRepository _repository;

  Future<void> execute(String roomId) async {
    final room = CallRoom(roomId);
    _repository.closeCall(room, endedAt: DateTime.now());
    // Each lets go of this call at once: a call joined while a slow leave
    // finishes is not theirs to end.
    final leaving = [
      _repository.disconnectMedia(),
      _repository.stopMediaKeys(),
      _repository.leaveMembership(room),
    ];
    try {
      await Future.wait(leaving);
    } finally {
      await _sendLine(room);
    }
  }

  /// A line not written is a call with no line in the chat.
  Future<void> _sendLine(CallRoom room) async {
    try {
      await _repository.sendCallLine(room);
    } on CallException {
      // The data layer logs it.
    }
  }
}
