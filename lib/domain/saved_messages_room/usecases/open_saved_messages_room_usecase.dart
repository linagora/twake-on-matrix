import 'package:twake_chat/domain/saved_messages_room/repositories/saved_messages_room_repository.dart';

class OpenSavedMessagesRoomUseCase {
  const OpenSavedMessagesRoomUseCase(this._repository);

  final SavedMessagesRoomRepository _repository;

  /// Returns the id of the user's saved messages room, created on first use.
  ///
  /// Account data has no compare-and-swap, so the stored id is read from the
  /// server again before and after the write: a room another device stored
  /// meanwhile wins. The room created here is discarded only while its id was
  /// never written, since another device may already use it afterwards.
  ///
  /// Throws a `SavedMessagesRoomException`.
  Future<String> execute({required String name}) async {
    final stored = await _repository.fetchRoomId();
    if (stored != null && await _repository.isUsable(stored)) return stored;

    final created = await _repository.createRoom(name: name);
    final String? before;
    try {
      before = await _otherUsableRoom(created, ignored: stored);
    } on Object {
      await _repository.discardRoom(created);
      rethrow;
    }
    if (before != null) {
      await _repository.discardRoom(created);
      return before;
    }

    await _repository.saveRoomId(created);
    return await _otherUsableRoom(created) ?? created;
  }

  Future<String?> _otherUsableRoom(String created, {String? ignored}) async {
    final latest = await _repository.fetchRoomId();
    if (latest == null) return null;
    final isAlreadyKnown = latest == created || latest == ignored;
    if (isAlreadyKnown) return null;
    return await _repository.isUsable(latest) ? latest : null;
  }
}
