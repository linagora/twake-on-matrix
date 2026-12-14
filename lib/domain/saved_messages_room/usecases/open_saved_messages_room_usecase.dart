import 'dart:async';

import 'package:twake_chat/domain/saved_messages_room/exceptions/saved_messages_room_exception.dart';
import 'package:twake_chat/domain/saved_messages_room/repositories/saved_messages_room_repository.dart';

class OpenSavedMessagesRoomUseCase {
  const OpenSavedMessagesRoomUseCase(this._repository);

  final SavedMessagesRoomRepository _repository;

  /// Returns the id of the user's notes room: the stored one, else the oldest
  /// one held, else a new one. When the server cannot be read, only the synced
  /// room is reused, nothing is created.
  ///
  /// Account data has no compare-and-swap, so the stored id is read from the
  /// server again before and after the write: a room another device stored
  /// meanwhile wins. The room created here is discarded only while its id was
  /// never written, since another device may already use it afterwards.
  ///
  /// Throws a `SavedMessagesRoomException`.
  Future<String> execute({required String name}) async {
    final String? stored;
    try {
      stored = await _repository.fetchRoomId();
    } on SavedMessagesRoomFailedException catch (error, stackTrace) {
      return _syncedRoom(error, stackTrace);
    }
    if (stored != null && await _repository.isUsable(stored)) {
      return _keep(stored);
    }

    final held = await _repository.findOldestRoom();
    if (held != null) return _storeHeld(held, stored: stored);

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

  Future<String> _syncedRoom(Object error, StackTrace stackTrace) async {
    final synced = await _repository.watchRoomId().first;
    if (synced != null && await _repository.isUsable(synced)) return synced;
    Error.throwWithStackTrace(error, stackTrace);
  }

  Future<String> _storeHeld(String held, {String? stored}) async {
    final before = await _otherUsableRoom(held, ignored: stored);
    if (before != null) return _keep(before);
    await _repository.saveRoomId(held);
    return _keep(await _otherUsableRoom(held) ?? held);
  }

  String _keep(String roomId) {
    unawaited(_repository.leaveEmptyDuplicates(roomId));
    return roomId;
  }

  Future<String?> _otherUsableRoom(String created, {String? ignored}) async {
    final latest = await _repository.fetchRoomId();
    if (latest == null) return null;
    final isAlreadyKnown = latest == created || latest == ignored;
    if (isAlreadyKnown) return null;
    return await _repository.isUsable(latest) ? latest : null;
  }
}
