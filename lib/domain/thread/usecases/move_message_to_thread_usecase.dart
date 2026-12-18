import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/domain/thread/exceptions/move_to_thread_exception.dart';
import 'package:twake_chat/domain/thread/policy/move_to_thread_policy.dart';
import 'package:twake_chat/domain/thread/repositories/thread_move_repository.dart';

final class MoveMessageToThreadUseCase {
  const MoveMessageToThreadUseCase(this._repository, this._policy);

  final ThreadMoveRepository _repository;
  final MoveToThreadPolicy _policy;

  Future<String> execute(
    MovableMessage message, {
    required Map<String, Object?> content,
  }) async {
    if (!_policy.allows(message)) {
      throw MoveToThreadNotAllowedException(message.eventId);
    }
    final threadRootId = await _repository.findThreadRootFor(message);
    if (threadRootId == null) {
      throw MoveToThreadNoTargetException(message.eventId);
    }
    await _sendCopy(message, threadRootId, content);
    await _redactOriginal(message, threadRootId);
    return threadRootId;
  }

  Future<void> _sendCopy(
    MovableMessage message,
    String threadRootId,
    Map<String, Object?> content,
  ) async {
    try {
      await _repository.sendCopyToThread(
        message,
        threadRootId: threadRootId,
        content: content,
      );
    } on Exception {
      throw MoveToThreadSendFailedException(message.eventId);
    }
  }

  Future<void> _redactOriginal(
    MovableMessage message,
    String threadRootId,
  ) async {
    try {
      await _repository.redact(message);
    } on Exception {
      throw MoveToThreadOriginalKeptException(message.eventId, threadRootId);
    }
  }
}
