import 'dart:async';

import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_room_forgetter.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_room_joiner.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_reader.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_watcher.dart';

class FakeArchivedRoomsSource
    implements
        ArchivedRoomsReader,
        ArchivedRoomsWatcher,
        ArchivedRoomJoiner,
        ArchivedRoomForgetter {
  final List<String> calls = [];
  List<ArchiveEntry> records = [];
  List<ArchiveEntry> left = [];
  List<ArchiveEntry> server = [];
  Object? serverError;
  Completer<void>? serverGate;
  int serverReads = 0;
  Completer<void>? recordsGate;
  int recordReads = 0;
  int leftReads = 0;
  Object? leftError;
  Set<String> present = {};
  final Set<String> forgotten = {};
  Object? loadError;
  Object? joinError;
  Object? removeError;
  Completer<void>? removeGate;
  Object? waitError;
  Object? forgetError;
  final Set<String> failingForgets = {};
  Completer<void>? gate;
  final StreamController<void> changes = StreamController.broadcast();

  @override
  String? accountId = '@me:example.org';

  @override
  Stream<void> watchChanges() => changes.stream;

  @override
  Future<List<ArchiveEntry>> readRecords() async {
    recordReads++;
    await recordsGate?.future;
    if (loadError != null) throw loadError!;
    return records;
  }

  @override
  Future<List<ArchiveEntry>> readLeftRooms() async {
    leftReads++;
    if (leftError != null) throw leftError!;
    return left;
  }

  @override
  Future<List<ArchiveEntry>> readServerRooms() async {
    serverReads++;
    await serverGate?.future;
    if (serverError != null) throw serverError!;
    return server;
  }

  @override
  Set<String> presentRoomIds() => present;

  @override
  bool isForgotten(String roomId) => forgotten.contains(roomId);

  @override
  Future<void> join(String roomId) async {
    calls.add('join $roomId');
    await gate?.future;
    if (joinError != null) throw joinError!;
  }

  @override
  Future<void> waitForJoin(String roomId) async {
    calls.add('waitForJoin $roomId');
    if (waitError != null) throw waitError!;
  }

  @override
  Future<void> forget(String roomId) async {
    calls.add('forget $roomId');
    await gate?.future;
    if (forgetError != null && failingForgets.isEmpty) throw forgetError!;
    if (failingForgets.contains(roomId)) throw forgetError!;
    records = [...records]..removeWhere((room) => room.roomId == roomId);
  }

  @override
  Future<void> dropForgotten(String roomId) async {
    calls.add('dropForgotten $roomId');
    if (removeError != null) throw removeError!;
    records = [...records]..removeWhere((room) => room.roomId == roomId);
  }

  @override
  Future<void> removeRecord(String roomId) async {
    calls.add('removeRecord $roomId');
    await removeGate?.future;
    if (removeError != null) throw removeError!;
    records = [...records]..removeWhere((room) => room.roomId == roomId);
  }
}
