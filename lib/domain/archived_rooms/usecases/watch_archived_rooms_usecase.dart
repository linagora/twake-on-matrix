import 'dart:async';

import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_snapshot.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/domain/archived_rooms/policy/archived_rooms_policy.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_reader.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_rooms_watcher.dart';

class WatchArchivedRoomsUseCase {
  const WatchArchivedRoomsUseCase(this._reader, this._watcher, this._policy);

  final ArchivedRoomsReader _reader;
  final ArchivedRoomsWatcher _watcher;
  final ArchivedRoomsPolicy _policy;

  Stream<ArchiveSnapshot> execute() =>
      _ArchiveWatch(_reader, _watcher, _policy).stream;
}

class _ArchiveWatch {
  _ArchiveWatch(this._reader, this._watcher, this._policy) {
    _output = StreamController(onListen: _start, onCancel: _stop);
  }

  final ArchivedRoomsReader _reader;
  final ArchivedRoomsWatcher _watcher;
  final ArchivedRoomsPolicy _policy;
  late final StreamController<ArchiveSnapshot> _output;
  StreamSubscription<void>? _changes;
  List<ArchiveEntry> _serverRooms = const [];
  ServerArchiveStatus _serverArchive = ServerArchiveStatus.loading;
  bool _publishing = false;
  bool _stale = false;
  bool _stopped = false;

  Stream<ArchiveSnapshot> get stream => _output.stream;

  Future<void> _start() async {
    _changes = _watcher.watchChanges().listen(
      (_) => unawaited(_publish()),
      onError: _output.addError,
    );
    await _publish();
    if (!_stopped) await _loadServerRooms();
  }

  Future<void> _stop() async {
    _stopped = true;
    await _changes?.cancel();
  }

  Future<void> _loadServerRooms() async {
    try {
      _serverRooms = await _reader.readServerRooms();
      _serverArchive = ServerArchiveStatus.loaded;
    } on ArchivedRoomsException {
      _serverArchive = ServerArchiveStatus.failed;
    }
    await _publish();
  }

  Future<void> _publish() async {
    if (_stopped) return;
    if (_publishing) {
      _stale = true;
      return;
    }
    _publishing = true;
    try {
      do {
        _stale = false;
        await _emit();
      } while (_stale && !_stopped);
    } finally {
      _publishing = false;
    }
  }

  Future<void> _emit() async {
    final serverArchive = _serverArchive;
    try {
      final snapshot = await _read(_serverRooms, serverArchive);
      if (snapshot != null) _output.add(snapshot);
    } on ArchivedRoomsException catch (error, stackTrace) {
      _output.addError(error, stackTrace);
    } on Exception catch (error, stackTrace) {
      _output.addError(
        ArchivedRoomActionFailedException(cause: error),
        stackTrace,
      );
    }
  }

  Future<ArchiveSnapshot?> _read(
    List<ArchiveEntry> serverRooms,
    ServerArchiveStatus serverArchive,
  ) async {
    final records = await _reader.readRecords();
    if (_stopped) return null;
    final left = await _reader.readLeftRooms();
    if (_stopped) return null;
    return ArchiveSnapshot(
      accountId: _reader.accountId,
      rooms: _policy.merge(
        records: records,
        legacy: [
          ...left,
          ...serverRooms.where((room) => !_reader.isForgotten(room.roomId)),
        ],
        presentRoomIds: _reader.presentRoomIds(),
      ),
      serverArchive: serverArchive,
    );
  }
}
