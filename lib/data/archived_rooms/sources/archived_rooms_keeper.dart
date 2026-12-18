import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/archived_rooms/datasources/archived_rooms_datasource.dart';
import 'package:twake_chat/data/archived_rooms/models/archived_rooms_content.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';

class ArchivedRoomsKeeper {
  ArchivedRoomsKeeper(
    this._datasourceOf, {
    DateTime Function() now = DateTime.now,
  }) : _now = now;

  final ArchivedRoomsDatasource Function(Client client) _datasourceOf;
  final DateTime Function() _now;
  final Map<Client, _AccountWatch> _watches = {};

  Future<void> watch(List<Client> clients) {
    final cancels = <Future<void>>[];
    _watches.removeWhere((client, watch) {
      if (clients.contains(client)) return false;
      cancels.add(watch.cancel());
      return true;
    });
    for (final client in clients) {
      _watches.putIfAbsent(client, () => _AccountWatch(this, client)..start());
    }
    return Future.wait(cancels);
  }

  Future<void> dispose() => watch(const []);

  Future<void> forgetAndDrop(Room room) async {
    await room.forget();
    await dropForgotten(room.client, room.id);
  }

  Future<void> dropForgotten(Client client, String roomId) =>
      _settle(() => _datasourceOf(client).dropForgotten(roomId));

  Future<void> _settle(Future<void> Function() write) async {
    try {
      await write();
    } on ArchivedRoomsException {
      return;
    }
  }

  ArchiveEntry _describe(Room room, {MatrixEvent? departure}) {
    final content = departure?.content;
    final banned = content?['membership'] == 'ban';
    final sender = departure?.senderId;
    final reason = content?['reason'];
    return ArchiveEntry(
      roomId: room.id,
      name: room.getLocalizedDisplayname(),
      isDirect: room.isDirectChat,
      leftAt: departure?.originServerTs ?? _now(),
      avatarUrl: room.avatar?.toString(),
      ban: banned
          ? ArchiveBan(
              by: sender == null
                  ? null
                  : room
                        .unsafeGetUserFromMemoryOrFallback(sender)
                        .calcDisplayname(),
              reason: reason is String && reason.isNotEmpty ? reason : null,
            )
          : null,
    );
  }
}

class _AccountWatch {
  _AccountWatch(this._keeper, this._client);

  final ArchivedRoomsKeeper _keeper;
  final Client _client;

  StreamSubscription<SyncUpdate>? _syncs;
  Map<String, Room> _joined = {};
  Set<String> _recorded = {};
  bool _isCancelled = false;

  Future<void> start() async {
    try {
      await _client.accountDataLoading;
      await _client.roomsLoading;
    } on Exception catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: account not loaded', exception, stackTrace);
    }
    if (_isCancelled) return;
    _joined = _joinedRooms();
    _recorded = _recordedIds();
    _syncs = _client.onSync.stream.listen(_onSync);
  }

  Future<void> cancel() async {
    _isCancelled = true;
    await _syncs?.cancel();
  }

  void _onSync(SyncUpdate update) {
    _recordDepartures(update);
    final joined = _joinedRooms();
    final rejoined = [
      for (final roomId in joined.keys)
        if (!_joined.containsKey(roomId)) roomId,
    ];
    if (rejoined.isNotEmpty) {
      unawaited(
        _keeper._settle(
          () => _keeper._datasourceOf(_client).markRejoined(rejoined),
        ),
      );
    }
    _joined = joined;
    final touched = update.accountData?.any(
      (data) => data.type == ArchivedRoomsContent.accountDataType,
    );
    if (touched ?? false) unawaited(_dropForgottenElsewhere());
  }

  void _recordDepartures(SyncUpdate update) {
    for (final MapEntry(key: roomId, value: left)
        in update.rooms?.leave?.entries ??
            const <MapEntry<String, LeftRoomUpdate>>[]) {
      final room = _joined[roomId];
      if (room == null) continue;
      try {
        _recordDeparture(room, left);
      } on Exception catch (exception, stackTrace) {
        Logs().w(
          'ArchivedRooms: departure not recorded',
          exception,
          stackTrace,
        );
      }
    }
  }

  void _recordDeparture(Room room, LeftRoomUpdate left) {
    final departure = [...?left.state, ...?left.timeline?.events]
        .where(
          (event) =>
              event.type == EventTypes.RoomMember &&
              event.stateKey == _client.userID,
        )
        .lastOrNull;
    final entry = _keeper._describe(room, departure: departure);
    unawaited(
      _keeper._settle(() => _keeper._datasourceOf(_client).addRecord(entry)),
    );
  }

  Map<String, Room> _joinedRooms() => {
    for (final room in _client.rooms)
      if (room.membership == Membership.join) room.id: room,
  };

  Set<String> _recordedIds() => {
    for (final entry in ArchivedRoomsContent.parse(
      _client.accountData[ArchivedRoomsContent.accountDataType]?.content,
    ))
      entry.roomId,
  };

  Future<void> _dropForgottenElsewhere() async {
    final previous = _recorded;
    _recorded = _recordedIds();
    if (_recorded.length >= ArchivedRoomsContent.maxRecords) return;
    for (final roomId in previous.difference(_recorded)) {
      if (_isCancelled) return;
      try {
        await _keeper._datasourceOf(_client).removeLocalRoom(roomId);
      } on Exception catch (exception, stackTrace) {
        Logs().w('ArchivedRooms: local room kept', exception, stackTrace);
      }
    }
  }
}
