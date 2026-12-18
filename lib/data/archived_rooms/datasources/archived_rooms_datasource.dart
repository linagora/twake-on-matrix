import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';

abstract interface class ArchivedRoomsDatasource {
  Future<void> addRecord(ArchiveEntry entry);

  Future<void> dropForgotten(String roomId);

  Future<void> markRejoined(Iterable<String> roomIds);

  Future<void> removeLocalRoom(String roomId);
}
