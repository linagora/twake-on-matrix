import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_room_forgetter.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_room_joiner.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_reader.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_watcher.dart';

class SignedOutArchivedRooms
    implements
        ArchivedRoomsReader,
        ArchivedRoomJoiner,
        ArchivedRoomForgetter,
        ArchivedRoomsWatcher {
  const SignedOutArchivedRooms();

  @override
  String? get accountId => null;

  @override
  Stream<void> watchChanges() => const Stream.empty();

  @override
  Set<String> presentRoomIds() => const {};

  @override
  bool isForgotten(String roomId) => false;

  @override
  Future<List<ArchiveEntry>> readRecords() => _noAccount();

  @override
  Future<List<ArchiveEntry>> readLeftRooms() => _noAccount();

  @override
  Future<List<ArchiveEntry>> readServerRooms() => _noAccount();

  @override
  Future<void> join(String roomId) => _noAccount();

  @override
  Future<void> removeRecord(String roomId) => _noAccount();

  @override
  Future<void> waitForJoin(String roomId) => _noAccount();

  @override
  Future<void> forget(String roomId) => _noAccount();

  @override
  Future<void> dropForgotten(String roomId) => _noAccount();

  Future<Never> _noAccount() =>
      Future.error(const ArchivedRoomsNoAccountException());
}
