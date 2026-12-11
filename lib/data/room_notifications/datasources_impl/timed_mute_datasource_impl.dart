import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/room_notifications/datasources/timed_mute_datasource.dart';

class TimedMuteDatasourceImpl implements TimedMuteDatasource {
  const TimedMuteDatasourceImpl(this._client);

  static const prefsType = 'app.twake.chat.room_notification_prefs';
  static const _muteUntilKey = 'mute_until';

  final Client _client;

  Map<String, Object?> get _rooms =>
      _client.accountData[prefsType]?.content.tryGetMap<String, Object?>(
        'rooms',
      ) ??
      const {};

  @override
  Map<String, DateTime> muteEnds() => {
    for (final MapEntry(key: roomId, value: entry) in _rooms.entries)
      if (entry case {_muteUntilKey: final Object? value})
        if (_endOf(value) case final end?) roomId: end,
  };

  static DateTime? _endOf(Object? value) =>
      value is num && value.isFinite && value > 0 && value <= 8640000000000000
      ? DateTime.fromMillisecondsSinceEpoch(value.toInt())
      : null;

  @override
  Future<void> notifyEveryMessage(String roomId) async {
    // The server, not the local level: an optimistic echo may already show
    // « notify » while its request is still pending.
    for (final kind in [PushRuleKind.override, PushRuleKind.room]) {
      try {
        await _client.deletePushRule(kind, roomId);
      } on MatrixException catch (e) {
        if (e.error != MatrixError.M_NOT_FOUND) rethrow;
      }
    }
  }

  @override
  Future<void> dropMuteEnd(String roomId, {DateTime? endingAt}) async {
    final cached = _rooms[roomId];
    if (cached is! Map || !cached.containsKey(_muteUntilKey)) return;
    // The cache waits for the sync echo of our previous write.
    final Map<String, Object?> content;
    try {
      content = await _client.getAccountData(_client.userID!, prefsType);
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_NOT_FOUND) return;
      rethrow;
    }
    final rooms = Map<String, Object?>.of(
      content.tryGetMap<String, Object?>('rooms') ?? const {},
    );
    final entry = rooms[roomId];
    if (entry is! Map || !entry.containsKey(_muteUntilKey)) return;
    if (endingAt != null && _endOf(entry[_muteUntilKey]) != endingAt) return;
    final kept = Map<String, Object?>.of(entry.cast<String, Object?>())
      ..remove(_muteUntilKey);
    kept.isEmpty ? rooms.remove(roomId) : rooms[roomId] = kept;
    await _client.setAccountData(
      _client.userID!,
      prefsType,
      Map<String, Object?>.of(content)..['rooms'] = rooms,
    );
  }
}
