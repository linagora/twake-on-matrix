import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/archived_rooms/datasources/archived_rooms_datasource.dart';
import 'package:twake_chat/data/archived_rooms/models/archived_rooms_content.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';

class ArchivedRoomsDatasourceImpl implements ArchivedRoomsDatasource {
  const ArchivedRoomsDatasourceImpl(this._client, this._sessions);

  final Client _client;
  final ArchivedRoomsSessions _sessions;

  static const _type = ArchivedRoomsContent.accountDataType;

  String get _userId =>
      _client.userID ?? (throw const ArchivedRoomsNoAccountException());

  @override
  Future<void> removeLocalRoom(String roomId) async {
    bool isLeft(Room room) =>
        room.id == roomId && room.membership == Membership.leave;
    await _client.database.transaction(() async {
      if (!_client.rooms.any(isLeft)) return;
      await _client.database.forgetRoom(roomId);
      _client.rooms.removeWhere(isLeft);
    });
  }

  @override
  Future<void> addRecord(ArchiveEntry entry) => _write(
    'addRecord',
    (content) => ArchivedRoomsContent.upsert(content, entry),
    skipIf: (session) => session.isForgotten(entry.roomId),
  );

  @override
  Future<void> dropForgotten(String roomId) async {
    await Future.wait([
      _sessions.of(_client).markForgotten(roomId),
      _removeRecord(roomId),
    ]);
  }

  @override
  Future<void> markRejoined(Iterable<String> roomIds) => _guard(
    'markRejoined',
    () => _sessions.of(_client).clearForgotten(roomIds),
  );

  Future<void> _removeRecord(String roomId) => _write(
    'removeRecord',
    (content) =>
        ArchivedRoomsContent.parse(
          content,
        ).any((entry) => entry.roomId == roomId)
        ? ArchivedRoomsContent.remove(content, roomId)
        : null,
  );

  Future<void> _write(
    String operation,
    Map<String, Object?>? Function(Map<String, Object?>? content) change, {
    bool Function(ArchivedRoomsSession session)? skipIf,
  }) => _guard(operation, () async {
    final session = _sessions.of(_client);
    await session.serialize(() async {
      if (skipIf?.call(session) ?? false) return;
      final content = change(await _readContent());
      if (content == null) return;
      await _client.setAccountData(_userId, _type, content);
    });
  });

  Future<Map<String, Object?>?> _readContent() async {
    try {
      return await _client.getAccountData(_userId, _type);
    } on MatrixException catch (exception) {
      if (exception.error != MatrixError.M_NOT_FOUND) rethrow;
      return null;
    }
  }

  Future<T> _guard<T>(String operation, Future<T> Function() task) async {
    try {
      return await task();
    } on ArchivedRoomsException {
      rethrow;
    } on Exception catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: $operation failed', exception, stackTrace);
      throw ArchivedRoomActionFailedException(cause: exception);
    }
  }
}
