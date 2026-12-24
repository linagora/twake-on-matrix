import 'package:collection/collection.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';

class ArchivedRoomsContent {
  const ArchivedRoomsContent._();

  static const accountDataType = 'app.twake.chat.archived_rooms';
  static const maxRecords = 200;
  static const _latestMilliseconds = 8640000000000000;
  static const _rooms = 'rooms';

  static List<ArchiveEntry> parse(Map<String, Object?>? content) => [
    for (final record in _records(content))
      if (record case {'roomId': final String roomId}) _entry(roomId, record),
  ];

  static Map<String, Object?> upsert(
    Map<String, Object?>? content,
    ArchiveEntry entry,
  ) {
    final records = _records(content);
    final previous = records.where((record) => _isOf(record, entry.roomId));
    final kept = [
      _record(entry, previous.firstOrNull),
      ...records.where((record) => !_isOf(record, entry.roomId)),
    ];
    mergeSort(kept, compare: _newestDepartureFirst);
    return {...?content, _rooms: kept.take(maxRecords).toList()};
  }

  static Map<String, Object?> remove(
    Map<String, Object?>? content,
    String roomId,
  ) => {
    ...?content,
    _rooms: [
      for (final record in _records(content))
        if (!_isOf(record, roomId)) record,
    ],
  };

  static List<Object?> _records(Map<String, Object?>? content) {
    final rooms = content?[_rooms];
    return rooms is List ? rooms : const [];
  }

  static bool _isOf(Object? record, String roomId) =>
      record is Map && record['roomId'] == roomId;

  static int _newestDepartureFirst(Object? a, Object? b) =>
      (_leftAt(b) ?? -_latestMilliseconds - 1).compareTo(
        _leftAt(a) ?? -_latestMilliseconds - 1,
      );

  static int? _leftAt(Object? record) => switch (record) {
    {'leftAt': final num leftAt}
        when leftAt >= -_latestMilliseconds && leftAt <= _latestMilliseconds =>
      leftAt.toInt(),
    _ => null,
  };

  static ArchiveEntry _entry(String roomId, Map<Object?, Object?> record) {
    final name = record['name'];
    final leftAt = _leftAt(record);
    final avatarUrl = record['avatarUrl'];
    final ban = record['ban'];
    return ArchiveEntry(
      roomId: roomId,
      name: name is String ? name : '',
      isDirect: record['isDirect'] == true,
      leftAt: leftAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(leftAt),
      avatarUrl: avatarUrl is String ? avatarUrl : null,
      ban: ban is Map
          ? ArchiveBan(by: _string(ban['by']), reason: _string(ban['reason']))
          : null,
    );
  }

  static String? _string(Object? value) => value is String ? value : null;

  static Map<String, Object?> _record(ArchiveEntry entry, Object? previous) {
    final ban = entry.ban;
    return {
      if (previous is Map)
        for (final MapEntry(:key, :value) in previous.entries)
          if (key is String && key != 'ban') key: value,
      'roomId': entry.roomId,
      'name': entry.name,
      'isDirect': entry.isDirect,
      'leftAt': ?entry.leftAt?.millisecondsSinceEpoch,
      'avatarUrl': ?entry.avatarUrl,
      if (ban != null) 'ban': {'by': ban.by, 'reason': ban.reason},
    };
  }
}
