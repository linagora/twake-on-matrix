import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/room_notifications/datasources/timed_mute_datasource.dart';

class TimedMuteDatasourceImpl implements TimedMuteDatasource {
  const TimedMuteDatasourceImpl(this._client);

  static const prefsType = 'app.twake.chat.room_notification_prefs';
  static const _muteUntilKey = 'mute_until';
  static const _suppressRoomMentionRulePrefix =
      'app.twake.chat.suppress_room_mention.';
  static const _notifyWithSound = [
    'notify',
    {'set_tweak': 'sound', 'value': 'default'},
  ];

  static final _lastAction = Expando<Future<void>>();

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

  @override
  Future<DateTime?> muteEndOf(String roomId) async {
    // The server, not the cache: a sync built before another client cleared
    // the end may still hold it.
    final rooms = (await _readServerPrefs())?.tryGetMap<String, Object?>(
      'rooms',
    );
    return switch (rooms?[roomId]) {
      {_muteUntilKey: final Object? value} => _endOf(value),
      _ => null,
    };
  }

  static DateTime? _endOf(Object? value) =>
      value is num && value.isFinite && value > 0 && value <= 8640000000000000
      ? DateTime.fromMillisecondsSinceEpoch(value.toInt())
      : null;

  @override
  Future<void> notifyEveryMessage(String roomId) async {
    // The server, not the local level: an optimistic echo may already show
    // « notify » while its request is still pending.
    for (final kind in [PushRuleKind.override, PushRuleKind.room]) {
      await _unlessNotFound(() => _client.deletePushRule(kind, roomId));
    }
    // « Suppress @room » keeps its own rule, whose actions follow the level.
    await _unlessNotFound(
      () => _client.setPushRuleActions(
        PushRuleKind.override,
        '$_suppressRoomMentionRulePrefix$roomId',
        _notifyWithSound,
      ),
    );
  }

  static Future<void> _unlessNotFound(Future<void> Function() request) async {
    try {
      await request();
    } on MatrixException catch (e) {
      if (e.error != MatrixError.M_NOT_FOUND) rethrow;
    }
  }

  @override
  Future<bool> dropMuteEnd(String roomId, {DateTime? endingAt}) async {
    // The server, not the cache: our last write or another client's may not
    // have synced back yet.
    final content = await _readServerPrefs();
    if (content == null) return false;
    final rooms = Map<String, Object?>.of(
      content.tryGetMap<String, Object?>('rooms') ?? const {},
    );
    final entry = rooms[roomId];
    if (!_hasEnd(entry) || !_endsAt(entry, endingAt)) return false;
    _removeEnd(rooms, roomId, entry as Map);
    await _client.setAccountData(
      _client.userID!,
      prefsType,
      Map<String, Object?>.of(content)..['rooms'] = rooms,
    );
    return true;
  }

  @override
  Future<T> exclusively<T>(Future<T> Function() action) {
    final result = (_lastAction[_client] ?? Future<void>.value()).then(
      (_) => action(),
    );
    _lastAction[_client] = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  static bool _hasEnd(Object? entry) =>
      entry is Map && entry.containsKey(_muteUntilKey);

  static bool _endsAt(Object? entry, DateTime? end) =>
      end == null || _endOf((entry as Map)[_muteUntilKey]) == end;

  static void _removeEnd(Map<String, Object?> rooms, String roomId, Map entry) {
    final kept = Map<String, Object?>.of(entry.cast<String, Object?>())
      ..remove(_muteUntilKey);
    kept.isEmpty ? rooms.remove(roomId) : rooms[roomId] = kept;
  }

  Future<Map<String, Object?>?> _readServerPrefs() async {
    try {
      return await _client.getAccountData(_client.userID!, prefsType);
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_NOT_FOUND) return null;
      rethrow;
    }
  }
}
