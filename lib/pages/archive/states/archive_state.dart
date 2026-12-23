import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';

part 'archive_state.freezed.dart';

enum ArchiveActionResult {
  done,
  rejoinedNotSynced,
  invitationRequired,
  failed,
  ignored,
}

@freezed
abstract class ArchiveState with _$ArchiveState {
  const ArchiveState._();

  const factory ArchiveState({
    @Default(<String>{}) Set<String> pendingRoomIds,
    @Default(<String>{}) Set<String> removedRoomIds,
    @Default(false) bool isClearing,
  }) = _ArchiveState;

  bool get isBusy => isClearing || pendingRoomIds.isNotEmpty;

  List<ArchiveEntry> visibleRooms(List<ArchiveEntry> rooms) => [
    for (final room in rooms)
      if (!removedRoomIds.contains(room.roomId)) room,
  ];
}
