import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/account_data/sources/account_data_write_retry.dart';
import 'package:twake_chat/data/archived_rooms/datasources/archived_rooms_datasource.dart';
import 'package:twake_chat/data/archived_rooms/models/archived_rooms_content.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_room_forgetter.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_room_joiner.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_reader.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_watcher.dart';

class ArchivedRoomsDatasourceImpl
    implements
        ArchivedRoomsDatasource,
        ArchivedRoomsReader,
        ArchivedRoomJoiner,
        ArchivedRoomForgetter,
        ArchivedRoomsWatcher {
  const ArchivedRoomsDatasourceImpl(this._client, this._sessions, this._retry);

  final Client _client;
  final ArchivedRoomsSessions _sessions;
  final AccountDataWriteRetry _retry;

  static const _type = ArchivedRoomsContent.accountDataType;
  static const _roomsPerRequest = 50;
  static const _requestTimeout = Duration(seconds: 30);
  static const _archiveTimeout = Duration(seconds: 30);
  static const _joinedRoomSyncTimeout = Duration(seconds: 10);

  String get _userId =>
      _client.userID ?? (throw const ArchivedRoomsNoAccountException());

  @override
  Future<Set<String>> forgottenAmong(Set<String> roomIds) => _guard(
    'forgottenAmong',
    () async => {
      for (final asked in roomIds.slices(_roomsPerRequest))
        ...asked.toSet().difference(await _knownToTheServer(asked)),
    },
  );

  Future<Set<String>> _knownToTheServer(List<String> roomIds) async {
    final filter = Filter(
      accountData: EventFilter(types: const []),
      presence: EventFilter(types: const []),
      room: RoomFilter(
        rooms: roomIds,
        includeLeave: true,
        state: StateFilter(lazyLoadMembers: true),
        timeline: StateFilter(limit: 1),
      ),
    );
    final update = await _client.sync(
      filter: jsonEncode(filter.toJson()),
      setPresence: _client.syncPresence,
    );
    final rooms = update.rooms;
    return {
      ...?rooms?.leave?.keys,
      ...?rooms?.join?.keys,
      ...?rooms?.invite?.keys,
      ...?rooms?.knock?.keys,
    };
  }

  @override
  String? get accountId => _client.userID;

  @override
  Stream<void> watchChanges() => Stream.multi((listener) {
    var present = presentRoomIds();
    final forgets = _sessions
        .of(_client)
        .forgets
        .listen((_) => listener.add(null));
    final subscription = _client.onSync.stream.listen(
      (update) {
        final previous = present;
        present = presentRoomIds();
        final presenceChanged = !const SetEquality<String>().equals(
          previous,
          present,
        );
        if (presenceChanged || _touchesArchive(update)) listener.add(null);
      },
      onError: listener.addError,
      onDone: listener.close,
    );
    listener.onCancel = () async {
      await subscription.cancel();
      await forgets.cancel();
    };
  });

  @override
  Future<List<ArchiveEntry>> readRecords() => _guard('readRecords', () async {
    await _client.accountDataLoading;
    return ArchivedRoomsContent.parse(_client.accountData[_type]?.content);
  });

  @override
  Future<List<ArchiveEntry>> readLeftRooms() =>
      _guard('readLeftRooms', () async {
        await _client.roomsLoading;
        return [
          for (final room in _client.rooms)
            if (room.membership == Membership.leave) _safeEntry(room, const []),
        ].nonNulls.toList();
      });

  @override
  Future<List<ArchiveEntry>> readServerRooms() =>
      _guard('readServerRooms', () async {
        final loaded = await _client.loadArchiveWithTimeline().timeout(
          _archiveTimeout,
        );
        return [
          for (final archived in loaded)
            _safeEntry(
              _client.getRoomById(archived.room.id) ?? archived.room,
              archived.timeline.events,
            ),
        ].nonNulls.toList();
      });

  ArchiveEntry? _safeEntry(Room room, List<Event> timeline) {
    try {
      return _legacyEntry(room, timeline);
    } on Exception catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: room skipped', exception, stackTrace);
      return null;
    }
  }

  bool _wasInvitation(MatrixEvent? event) {
    final previous = event?.unsigned?.tryGetMap<String, Object?>(
      'prev_content',
    );
    final before = previous?['membership'];
    return before == 'invite' || before == 'knock';
  }

  ArchiveEntry? _legacyEntry(Room room, List<Event> timeline) {
    final userId = _client.userID ?? '';
    final own =
        timeline.firstWhereOrNull(
          (event) =>
              event.type == EventTypes.RoomMember && event.stateKey == userId,
        ) ??
        room.getState(EventTypes.RoomMember, userId);
    final event = own is MatrixEvent ? own : null;
    if (_wasInvitation(event)) return null;
    return ArchiveEntry(
      roomId: room.id,
      name: room.getLocalizedDisplayname(),
      isDirect: room.isDirectChat,
      leftAt: event?.originServerTs,
      avatarUrl: room.avatar?.toString(),
      hasHistory: _client.getRoomById(room.id) != null,
    );
  }

  @override
  Set<String> presentRoomIds() => {
    for (final room in _client.rooms)
      if (room.membership == Membership.join ||
          room.membership == Membership.invite)
        room.id,
  };

  @override
  bool isForgotten(String roomId) => _sessions.of(_client).isForgotten(roomId);

  @override
  Future<void> join(String roomId) async {
    try {
      await _client.joinRoomById(roomId).timeout(_requestTimeout);
    } on MatrixException catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: join refused', exception, stackTrace);
      if (exception.error == MatrixError.M_FORBIDDEN || _isGone(exception)) {
        throw const ArchivedRoomInvitationRequiredException();
      }
      throw ArchivedRoomActionFailedException(cause: exception);
    } on Exception catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: join failed', exception, stackTrace);
      throw ArchivedRoomActionFailedException(cause: exception);
    }
    await markRejoined([roomId]);
  }

  @override
  Future<void> waitForJoin(String roomId) async {
    if (_client.getRoomById(roomId)?.membership == Membership.join) return;
    try {
      await _client
          .waitForRoomInSync(roomId, join: true)
          .timeout(_joinedRoomSyncTimeout);
    } on TimeoutException catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: joined room not synced', exception, stackTrace);
      throw const ArchivedRoomNotSyncedException();
    } on Exception catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: joined room wait failed', exception, stackTrace);
      throw ArchivedRoomActionFailedException(cause: exception);
    }
  }

  @override
  Future<void> forget(String roomId) => _guard('forget', () async {
    try {
      await _client.forgetRoom(roomId).timeout(_requestTimeout);
    } on MatrixException catch (exception) {
      if (!_isGone(exception)) rethrow;
    }
    await removeLocalRoom(roomId);
  });

  @override
  Future<void> removeLocalRoom(String roomId, {bool Function()? onlyIf}) async {
    await _dropLeftRoom(roomId, onlyIf: onlyIf);
    if (_client.rooms.any((room) => room.id == roomId)) return;
    _sessions.of(_client)
      ..markForgotten(roomId)
      ..announceForget();
  }

  Future<bool> _dropLeftRoom(String roomId, {bool Function()? onlyIf}) async {
    bool isLeft(Room room) =>
        room.id == roomId && room.membership == Membership.leave;
    var isDropped = false;
    await _client.database.transaction(() async {
      if (!_client.rooms.any(isLeft) || onlyIf?.call() == false) return;
      await _client.database.forgetRoom(roomId);
      _client.rooms.removeWhere(isLeft);
      isDropped = true;
    });
    return isDropped;
  }

  Future<bool> _dropLeftRoomIfForgotten(String roomId) async {
    if (!isForgotten(roomId)) return false;
    try {
      return await _dropLeftRoom(roomId, onlyIf: () => isForgotten(roomId));
    } on Exception catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: forgotten room kept', exception, stackTrace);
      return false;
    }
  }

  /// The mark is read now, not when the write gets its turn: a later forget
  /// queues its own removal, and a later join must not bring the record back.
  @override
  Future<void> addRecord(ArchiveEntry entry) async {
    if (!isForgotten(entry.roomId)) {
      await _write(
        'addRecord',
        (content) => ArchivedRoomsContent.upsert(content, entry),
      );
    }
    if (await _dropLeftRoomIfForgotten(entry.roomId)) {
      _sessions.of(_client).announceForget();
    }
  }

  /// The user is waiting: a retry of the removal, or of a write queued before
  /// it, goes on in the background.
  @override
  Future<void> dropForgotten(String roomId) async {
    final session = _sessions.of(_client)..markForgotten(roomId);
    await Future.wait([
      session.withoutRetries(removeRecord(roomId)),
      _dropLeftRoomIfForgotten(roomId).then((_) => session.announceForget()),
    ]);
  }

  @override
  Future<void> markRejoined(Iterable<String> roomIds) => _guard(
    'markRejoined',
    () async => _sessions.of(_client).clearForgotten(roomIds),
  );

  @override
  Future<void> removeRecord(String roomId) => _write(
    'removeRecord',
    (content) =>
        ArchivedRoomsContent.parse(
          content,
        ).any((entry) => entry.roomId == roomId)
        ? ArchivedRoomsContent.remove(content, roomId)
        : null,
  );

  Future<void> _write(
    String operation,
    Map<String, Object?>? Function(Map<String, Object?>? content) change,
  ) => _guard(operation, () async {
    final userId = _userId;
    final session = _sessions.of(_client);
    await session.serialize(
      () => _retry.run(() async {
        final content = change(await _readContent(userId));
        if (content == null) return;
        _checkSignedInAs(userId);
        await _client
            .setAccountData(userId, _type, content)
            .timeout(_requestTimeout);
      }, onRetry: session.announceRetry),
    );
  });

  /// The next login reuses the client: a write that waited in the queue or
  /// for a retry must not reach the list of another account.
  void _checkSignedInAs(String userId) {
    if (_client.userID != userId) throw const ArchivedRoomsNoAccountException();
  }

  Future<Map<String, Object?>?> _readContent(String userId) async {
    _checkSignedInAs(userId);
    try {
      return await _client
          .getAccountData(userId, _type)
          .timeout(_requestTimeout);
    } on MatrixException catch (exception) {
      if (exception.error != MatrixError.M_NOT_FOUND) rethrow;
      return null;
    }
  }

  bool _touchesArchive(SyncUpdate update) {
    final leftRooms = update.rooms?.leave ?? const {};
    final accountData = update.accountData ?? const [];
    return leftRooms.isNotEmpty ||
        accountData.any((data) => data.type == _type);
  }

  bool _isGone(MatrixException exception) =>
      exception.error == MatrixError.M_NOT_FOUND ||
      exception.response?.statusCode == 404;

  Future<T> _guard<T>(String operation, Future<T> Function() task) async {
    try {
      return await task();
    } on ArchivedRoomsException {
      rethrow;
    } on Exception catch (exception, stackTrace) {
      Logs().w('ArchivedRooms: $operation failed', exception, stackTrace);
      throw ArchivedRoomActionFailedException(cause: exception);
    }
  }
}
