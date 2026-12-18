import 'package:twake_chat/domain/thread/entities/movable_message.dart';

abstract interface class ThreadMoveDatasource {
  Future<String?> findThreadRootFor(MovableMessage message);

  Future<void> sendCopyToThread(
    MovableMessage message, {
    required String threadRootId,
    required Map<String, Object?> content,
  });

  Future<void> redact(MovableMessage message);
}
