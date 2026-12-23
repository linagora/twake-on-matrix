import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_snapshot.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/domain/archived_rooms/policy/archived_rooms_policy.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/watch_archived_rooms_usecase.dart';

import '../../fixtures/fake_archived_rooms_source.dart';

final _failed = ArchivedRoomActionFailedException(cause: Exception('failed'));

class _WatchCase {
  _WatchCase() {
    source
      ..records = [const ArchiveEntry(roomId: '!a')]
      ..left = [const ArchiveEntry(roomId: '!b')]
      ..present = {'!b'}
      ..server = [const ArchiveEntry(roomId: '!c')];
  }

  final source = FakeArchivedRoomsSource();
  final snapshots = <ArchiveSnapshot>[];
  final errors = <Object>[];
  late StreamSubscription<ArchiveSnapshot> subscription;

  void watch() {
    subscription = WatchArchivedRoomsUseCase(
      source,
      source,
      const ArchivedRoomsPolicy(),
    ).execute().listen(snapshots.add, onError: errors.add);
    addTearDown(subscription.cancel);
  }

  void expectShown(List<String> roomIds, ServerArchiveStatus serverArchive) {
    expect(
      snapshots.last.rooms.map((room) => room.roomId),
      unorderedEquals(roomIds),
    );
    expect(snapshots.last.serverArchive, serverArchive);
  }

  Future<void> changeRecords() async {
    source.records = [
      const ArchiveEntry(roomId: '!a'),
      const ArchiveEntry(roomId: '!d'),
    ];
    source.changes.add(null);
    await pumpEventQueue();
  }
}

typedef _Step = void Function(_WatchCase watchCase);

void _noStep(_WatchCase watchCase) {}

void _gateServer(_WatchCase watchCase) =>
    watchCase.source.serverGate = Completer();

void _releaseServer(_WatchCase watchCase) =>
    watchCase.source.serverGate!.complete();

void _forgetServerRoom(_WatchCase watchCase) =>
    watchCase.source.forgotten.add('!c');

void _failServer(_WatchCase watchCase) =>
    watchCase.source.serverError = _failed;

void _forgetThenFailServer(_WatchCase watchCase) {
  _forgetServerRoom(watchCase);
  _failServer(watchCase);
}

final List<(String, _Step, _Step, List<String>, ServerArchiveStatus)>
_changeCases = [
  (
    'a change while the server archive loads keeps the local list',
    _gateServer,
    _noStep,
    ['!a', '!d'],
    ServerArchiveStatus.loading,
  ),
  (
    'a server archive that arrives after a change is merged',
    _gateServer,
    _releaseServer,
    ['!a', '!d', '!c'],
    ServerArchiveStatus.loaded,
  ),
  (
    'a change merges again with the server archive already read',
    _noStep,
    _noStep,
    ['!a', '!d', '!c'],
    ServerArchiveStatus.loaded,
  ),
  (
    'a server room forgotten in the app leaves the list on the next change',
    _forgetServerRoom,
    _noStep,
    ['!a', '!d'],
    ServerArchiveStatus.loaded,
  ),
  (
    'a failed server archive keeps the local list on the next change',
    _failServer,
    _noStep,
    ['!a', '!d'],
    ServerArchiveStatus.failed,
  ),
  (
    'a server archive that fails after a forget keeps the local list',
    _forgetThenFailServer,
    _noStep,
    ['!a', '!d'],
    ServerArchiveStatus.failed,
  ),
];

void _loadingTests() {
  test(
    'shows the local archive, then reads and adds the server archive',
    () async {
      final watchCase = _WatchCase();
      final source = watchCase.source;
      source
        ..recordsGate = Completer()
        ..serverGate = Completer();

      watchCase.watch();
      await pumpEventQueue();
      expect(watchCase.snapshots, isEmpty);
      expect(source.serverReads, 0);

      source.recordsGate!.complete();
      await pumpEventQueue();
      watchCase.expectShown(['!a'], ServerArchiveStatus.loading);
      expect(source.serverReads, 1);

      source.serverGate!.complete();
      await pumpEventQueue();
      watchCase.expectShown(['!a', '!c'], ServerArchiveStatus.loaded);
    },
  );

  test('each snapshot names the account it was read for', () async {
    final watchCase = _WatchCase();

    watchCase.watch();
    await pumpEventQueue();

    expect(watchCase.snapshots.first.accountId, '@me:example.org');
  });
}

void _changeTests() {
  for (final (name, arrange, settle, shown, serverArchive) in _changeCases) {
    test(name, () async {
      final watchCase = _WatchCase();
      arrange(watchCase);
      watchCase.watch();
      await pumpEventQueue();

      await watchCase.changeRecords();
      settle(watchCase);
      await pumpEventQueue();

      watchCase.expectShown(shown, serverArchive);
      expect(watchCase.source.serverReads, 1);
      expect(watchCase.errors, isEmpty);
    });
  }

  test(
    'changes during a merge lead to one more merge with the latest records',
    () async {
      final watchCase = _WatchCase();
      final source = watchCase.source;
      watchCase.watch();
      await pumpEventQueue();
      final readsBefore = source.recordReads;
      source.recordsGate = Completer();

      source.changes
        ..add(null)
        ..add(null)
        ..add(null);
      await pumpEventQueue();
      source.records = [const ArchiveEntry(roomId: '!z')];
      source.recordsGate!.complete();
      await pumpEventQueue();

      expect(source.recordReads, readsBefore + 2);
      watchCase.expectShown(['!z', '!c'], ServerArchiveStatus.loaded);
    },
  );
}

void _failureTests() {
  test(
    'a failed read is reported and a later change shows the archive',
    () async {
      final watchCase = _WatchCase();
      watchCase.source.loadError = _failed;

      watchCase.watch();
      await pumpEventQueue();

      expect(watchCase.snapshots, isEmpty);
      expect(watchCase.errors, isNotEmpty);
      expect(
        watchCase.errors,
        everyElement(isA<ArchivedRoomActionFailedException>()),
      );

      watchCase.source.loadError = null;
      watchCase.source.changes.add(null);
      await pumpEventQueue();

      watchCase.expectShown(['!a', '!c'], ServerArchiveStatus.loaded);
    },
  );

  test('any other failure of a read is reported as a failed action', () async {
    final watchCase = _WatchCase();
    watchCase.source.leftError = const FormatException('left rooms');

    watchCase.watch();
    await pumpEventQueue();

    expect(watchCase.errors, isNotEmpty);
    expect(
      watchCase.errors,
      everyElement(
        isA<ArchivedRoomActionFailedException>().having(
          (failure) => failure.cause,
          'cause',
          isA<FormatException>(),
        ),
      ),
    );
    watchCase.source.leftError = null;
    watchCase.source.changes.add(null);
    await pumpEventQueue();

    watchCase.expectShown(['!a', '!c'], ServerArchiveStatus.loaded);
  });

  test('an error of the change feed reaches the listener', () async {
    final watchCase = _WatchCase();
    watchCase.watch();
    await pumpEventQueue();

    watchCase.source.changes.addError(_failed);
    await pumpEventQueue();

    expect(watchCase.errors.single, isA<ArchivedRoomActionFailedException>());
  });
}

void _cancellationTests() {
  test('a watch cancelled during its first read reads nothing more', () async {
    final watchCase = _WatchCase();
    final source = watchCase.source;
    source.recordsGate = Completer();
    watchCase.watch();
    await pumpEventQueue();
    source.changes.add(null);
    await pumpEventQueue();

    await watchCase.subscription.cancel();
    source.recordsGate!.complete();
    await pumpEventQueue();

    expect(source.recordReads, 1);
    expect(source.leftReads, 0);
    expect(source.serverReads, 0);
    expect(watchCase.snapshots, isEmpty);
  });

  test('a cancelled watch reads and shows nothing more', () async {
    final watchCase = _WatchCase();
    final source = watchCase.source;
    source.serverGate = Completer();
    watchCase.watch();
    await pumpEventQueue();
    final readsBefore = source.recordReads;

    await watchCase.subscription.cancel();
    source.serverGate!.complete();
    source.changes.add(null);
    await pumpEventQueue();

    expect(source.changes.hasListener, isFalse);
    expect(source.recordReads, readsBefore);
    expect(watchCase.snapshots, hasLength(1));
  });
}

void main() {
  group('watching the archive', () {
    _loadingTests();
    _changeTests();
    _failureTests();
    _cancellationTests();
  });
}
