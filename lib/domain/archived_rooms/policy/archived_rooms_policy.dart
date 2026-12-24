import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';

class ArchivedRoomsPolicy {
  const ArchivedRoomsPolicy();

  List<ArchiveEntry> merge({
    required List<ArchiveEntry> records,
    required List<ArchiveEntry> legacy,
    required Set<String> presentRoomIds,
  }) {
    final byId = <String, ArchiveEntry>{};
    for (final entry in [...records, ...legacy]) {
      final known = byId[entry.roomId];
      byId[entry.roomId] = known == null ? entry : _complete(known, entry);
    }
    byId.removeWhere((roomId, _) => presentRoomIds.contains(roomId));
    return byId.values.toList()..sort(_newestDepartureFirst);
  }

  ArchiveEntry _complete(ArchiveEntry known, ArchiveEntry other) =>
      known.copyWith(
        name: known.name.isEmpty ? other.name : known.name,
        leftAt: known.leftAt ?? other.leftAt,
        avatarUrl: known.avatarUrl ?? other.avatarUrl,
        isDirect: known.isDirect || other.isDirect,
        hasHistory: known.hasHistory || other.hasHistory,
      );

  int _newestDepartureFirst(ArchiveEntry a, ArchiveEntry b) {
    final (first, second) = (a.leftAt, b.leftAt);
    if (first != null && second != null) {
      final byTime = second.compareTo(first);
      return byTime != 0 ? byTime : a.roomId.compareTo(b.roomId);
    }
    if (first != null) return -1;
    if (second != null) return 1;
    return a.roomId.compareTo(b.roomId);
  }
}
