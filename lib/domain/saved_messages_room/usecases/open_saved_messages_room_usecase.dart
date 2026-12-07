import 'package:twake_chat/domain/saved_messages_room/repositories/saved_messages_room_repository.dart';

class OpenSavedMessagesRoomUseCase {
  const OpenSavedMessagesRoomUseCase(this._repository);

  final SavedMessagesRoomRepository _repository;

  /// Returns the id of the user's saved messages room, created on first use.
  ///
  /// Account data has no compare-and-swap, so the stored id is read from the
  /// server again before and after the write: a room another device stored
  /// meanwhile wins, and the one created here is discarded.
  ///
  /// Throws a `SavedMessagesRoomException`.
  Future<String> execute({required String name}) async {
    final stored = await _repository.fetchRoomId();
    if (stored != null && await _repository.isUsable(stored)) return stored;

    final created = await _repository.createRoom(name: name);
    try {
      return await _settle(created, stored: stored);
    } on Object {
      await _repository.discardRoom(created);
      rethrow;
    }
  }

  Future<String> _settle(String created, {String? stored}) async {
    final before = await _otherUsableRoom(created, ignored: stored);
    if (before != null) return _keep(before, discarding: created);

    await _repository.saveRoomId(created);
    final after = await _otherUsableRoom(created);
    if (after != null) return _keep(after, discarding: created);
    return created;
  }

  Future<String?> _otherUsableRoom(String created, {String? ignored}) async {
    final latest = await _repository.fetchRoomId();
    if (latest == null) return null;
    final isAlreadyKnown = latest == created || latest == ignored;
    if (isAlreadyKnown) return null;
    return await _repository.isUsable(latest) ? latest : null;
  }

  Future<String> _keep(String roomId, {required String discarding}) async {
    await _repository.discardRoom(discarding);
    return roomId;
  }
}
