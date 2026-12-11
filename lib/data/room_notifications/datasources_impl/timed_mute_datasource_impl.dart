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
    try {
      await _client.getRoomById(roomId)?.setPushRuleState(PushRuleState.notify);
    } on MatrixException catch (e) {
      // Another client already set the room back.
      if (e.error != MatrixError.M_NOT_FOUND) rethrow;
    }
  }

  @override
  Future<void> dropMuteEnd(String roomId) async {
    final rooms = Map<String, Object?>.of(_rooms);
    final entry = rooms[roomId];
    if (entry is! Map || !entry.containsKey(_muteUntilKey)) return;
    final kept = Map<String, Object?>.of(entry.cast<String, Object?>())
      ..remove(_muteUntilKey);
    kept.isEmpty ? rooms.remove(roomId) : rooms[roomId] = kept;
    final content = Map<String, Object?>.of(
      _client.accountData[prefsType]!.content,
    )..['rooms'] = rooms;
    await _client.setAccountData(_client.userID!, prefsType, content);
  }
}
