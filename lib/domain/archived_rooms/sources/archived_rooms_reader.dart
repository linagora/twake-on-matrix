import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';

abstract interface class ArchivedRoomsReader {
  String? get accountId;

  Future<List<ArchiveEntry>> readRecords();

  Future<List<ArchiveEntry>> readLeftRooms();

  Future<List<ArchiveEntry>> readServerRooms();

  Set<String> presentRoomIds();

  bool isForgotten(String roomId);
}
