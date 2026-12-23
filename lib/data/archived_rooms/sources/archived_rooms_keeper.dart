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

  Future<void> watch(List<Client> clients, {required bool catchUp}) {
    final cancels = <Future<void>>[];
    _watches.removeWhere((client, watch) {
      if (clients.contains(client)) return false;
      cancels.add(watch.cancel());
      return true;
    });
    for (final client in clients) {
      _watches.putIfAbsent(
        client,
        () => _AccountWatch(this, client)..start(catchUp: catchUp),
      );
    }
    return Future.wait(cancels);
  }

  Future<void> dispose() => watch(const [], catchUp: false);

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
  Set<String> _removed = {};
  final List<Set<String>> _checks = [];
  bool _catchesUp = false;
  bool _isCancelled = false;

  Future<void> start({required bool catchUp}) async {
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
    _catchesUp = catchUp && _client.prevBatch != null;
    final missed = _client.onSync.value;
    if (_catchesUp && missed != null) {
      _recordDepartures(missed, _leftBeforeStart);
    }
  }

  Future<void> cancel() async {
    _isCancelled = true;
    await _syncs?.cancel();
  }

  void _onSync(SyncUpdate update) {
    final catchesUp = _catchesUp;
    _catchesUp = false;
    _recordDepartures(
      update,
      (roomId, left) =>
          _joined[roomId] ??
          (catchesUp ? _leftBeforeStart(roomId, left) : null),
    );
    final joined = _joinedRooms();
    for (final check in _checks) {
      check.removeAll(update.rooms?.leave?.keys ?? const []);
    }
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

  Room? _leftBeforeStart(String roomId, LeftRoomUpdate left) {
    final previous = _departureOf(left)?.unsigned?['prev_content'];
    if (previous is! Map || previous['membership'] != 'join') return null;
    return _localLeftRoom(roomId);
  }

  Room? _localLeftRoom(String roomId) {
    final room = _client.getRoomById(roomId);
    return room?.membership == Membership.leave ? room : null;
  }

  void _recordDepartures(
    SyncUpdate update,
    Room? Function(String roomId, LeftRoomUpdate left) roomOf,
  ) {
    for (final MapEntry(key: roomId, value: left)
        in update.rooms?.leave?.entries ??
            const <MapEntry<String, LeftRoomUpdate>>[]) {
      final room = roomOf(roomId, left);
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

  MatrixEvent? _departureOf(LeftRoomUpdate left) =>
      [...?left.state, ...?left.timeline?.events]
          .where(
            (event) =>
                event.type == EventTypes.RoomMember &&
                event.stateKey == _client.userID,
          )
          .lastOrNull;

  void _recordDeparture(Room room, LeftRoomUpdate left) {
    final entry = _keeper._describe(room, departure: _departureOf(left));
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
    final unrecorded = _takeUnrecordedLeftRooms();
    if (unrecorded.isEmpty) return;
    final datasource = _keeper._datasourceOf(_client);
    final check = {...unrecorded};
    _checks.add(check);
    try {
      for (final roomId in await datasource.forgottenAmong(unrecorded)) {
        if (_isCancelled) return;
        await _dropLocalRoom(
          datasource,
          roomId,
          isStillForgotten: () =>
              !_isCancelled &&
              check.contains(roomId) &&
              !_recordedIds().contains(roomId),
        );
      }
    } on ArchivedRoomsException {
      _removed = {..._removed, ...unrecorded};
    } finally {
      _checks.remove(check);
    }
  }

  Set<String> _takeUnrecordedLeftRooms() {
    final recorded = _recordedIds();
    _removed = _removed.union(_recorded).difference(recorded);
    _recorded = recorded;
    if (recorded.length >= ArchivedRoomsContent.maxRecords) return const {};
    final removed = _removed;
    _removed = {};
    return {
      for (final roomId in removed)
        if (_localLeftRoom(roomId) != null) roomId,
    };
  }

  Future<void> _dropLocalRoom(
    ArchivedRoomsDatasource datasource,
    String roomId, {
    required bool Function() isStillForgotten,
  }) async {
    try {
      await datasource.removeLocalRoom(roomId, onlyIf: isStillForgotten);
    } on Exception catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: local room kept', exception, stackTrace);
    }
  }
}
