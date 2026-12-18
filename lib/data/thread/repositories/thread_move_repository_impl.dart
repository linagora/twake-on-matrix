import 'package:twake_chat/data/thread/datasources/thread_move_datasource.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/domain/thread/repositories/thread_move_repository.dart';

class ThreadMoveRepositoryImpl implements ThreadMoveRepository {
  const ThreadMoveRepositoryImpl(this._datasource);

  final ThreadMoveDatasource _datasource;

  @override
  Future<String?> findThreadRootFor(MovableMessage message) =>
      _datasource.findThreadRootFor(message);

  @override
  Future<void> sendCopyToThread(
    MovableMessage message, {
    required String threadRootId,
    required Map<String, Object?> content,
  }) => _datasource.sendCopyToThread(
    message,
    threadRootId: threadRootId,
    content: content,
  );

  @override
  Future<void> redact(MovableMessage message) => _datasource.redact(message);
}
