import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/pages/archive/providers/archive_controller.dart';
import 'package:twake_chat/pages/archive/providers/archive_snapshot_provider.dart';
import 'package:twake_chat/pages/archive/states/archive_state.dart';

import '../../../fixtures/archived_rooms_overrides.dart';
import '../../../fixtures/fake_archived_rooms_source.dart';

const _account = '@me:example.org';
const _failed = ArchivedRoomActionFailedException(cause: _Failure());

class _Failure implements Exception {
  const _Failure();
}

class _Archive {
  _Archive() {
    source.records = [
      for (final id in ['!a', '!b', '!c']) ArchiveEntry(roomId: id),
    ];
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: archivedRoomsOverrides(source),
    );
    container
      ..listen(archiveSnapshotProvider, (_, _) {})
      ..listen(archiveControllerProvider, (_, _) {});
  }

  final source = FakeArchivedRoomsSource();
  late final ProviderContainer container;

  ArchiveController get controller =>
      container.read(archiveControllerProvider.notifier);

  ArchiveState get state => container.read(archiveControllerProvider);

  List<String> get shown => state
      .visibleRooms(container.read(archiveSnapshotProvider).value!.rooms)
      .map((room) => room.roomId)
      .toList();

  Future<void> settle() => pumpEventQueue();

  Future<void> switchAccount() async {
    source.accountId = '@other:example.org';
    source.changes.add(null);
    await settle();
  }
}

Future<_Archive> _loaded() async {
  final archive = _Archive();
  await archive.settle();
  return archive;
}

typedef _Run = Future<ArchiveActionResult> Function(_Archive archive);

Future<ArchiveActionResult> _rejoinA(_Archive archive) =>
    archive.controller.rejoin('!a', accountId: _account);

Future<ArchiveActionResult> _forgetA(_Archive archive) =>
    archive.controller.forget('!a', accountId: _account);

final List<
  (
    String,
    void Function(FakeArchivedRoomsSource),
    _Run,
    ArchiveActionResult,
    List<String>,
  )
>
_outcomes = [
  (
    'a rejoin removes the row',
    (_) {},
    _rejoinA,
    ArchiveActionResult.done,
    ['!b', '!c'],
  ),
  (
    'a rejoin the sync does not bring in time removes the row and says so',
    (source) => source.waitError = const ArchivedRoomNotSyncedException(),
    _rejoinA,
    ArchiveActionResult.rejoinedNotSynced,
    ['!b', '!c'],
  ),
  (
    'a refused rejoin keeps the row and says a new invitation is needed',
    (source) =>
        source.joinError = const ArchivedRoomInvitationRequiredException(),
    _rejoinA,
    ArchiveActionResult.invitationRequired,
    ['!a', '!b', '!c'],
  ),
  (
    'a failed rejoin keeps the row',
    (source) => source.joinError = _failed,
    _rejoinA,
    ArchiveActionResult.failed,
    ['!a', '!b', '!c'],
  ),
  (
    'a forget removes the row',
    (_) {},
    _forgetA,
    ArchiveActionResult.done,
    ['!b', '!c'],
  ),
  (
    'a failed forget keeps the row to try again',
    (source) => source.forgetError = _failed,
    _forgetA,
    ArchiveActionResult.failed,
    ['!a', '!b', '!c'],
  ),
];

void _outcomeTests() {
  for (final (name, arrange, run, result, rows) in _outcomes) {
    test(name, () async {
      final archive = await _loaded();
      arrange(archive.source);

      expect(await run(archive), result);

      expect(archive.shown, rows);
      expect(archive.state.pendingRoomIds, isEmpty);
    });
  }
}

void _concurrencyTests() {
  test('a second tap while an action is pending does nothing', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();

    final first = _rejoinA(archive);
    await archive.settle();
    expect(await _rejoinA(archive), ArchiveActionResult.ignored);

    archive.source.gate!.complete();
    expect(await first, ArchiveActionResult.done);
    expect(
      archive.source.calls.where((call) => call == 'join !a'),
      hasLength(1),
    );
  });

  test('an action confirmed for another account does nothing', () async {
    final archive = await _loaded();

    final result = await archive.controller.forget(
      '!a',
      accountId: '@someone:example.org',
    );

    expect(result, ArchiveActionResult.ignored);
    expect(archive.source.calls, isEmpty);
  });

  test('an action that ends after the account changed says nothing', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();

    final pending = _forgetA(archive);
    await archive.settle();
    await archive.switchAccount();
    archive.source.gate!.complete();

    expect(await pending, ArchiveActionResult.ignored);
    expect(archive.state.removedRoomIds, isEmpty);
  });
}

void _clearTests() {
  test('clearing forgets every room', () async {
    final archive = await _loaded();

    final result = await archive.controller.clear(accountId: _account);

    expect(result, ArchiveActionResult.done);
    expect(archive.shown, isEmpty);
    expect(archive.source.calls.where((call) => call.startsWith('forget')), [
      'forget !a',
      'forget !b',
      'forget !c',
    ]);
  });
}

void _clearFailureTests() {
  test('a clear stops at the first failure and keeps the rest', () async {
    final archive = await _loaded();
    archive.source
      ..forgetError = _failed
      ..failingForgets.add('!b');

    final result = await archive.controller.clear(accountId: _account);

    expect(result, ArchiveActionResult.failed);
    expect(archive.shown, ['!b', '!c']);
    expect(archive.source.calls, [
      'forget !a',
      'dropForgotten !a',
      'forget !b',
    ]);
    expect(archive.state.isClearing, isFalse);
  });

  test('a clear is ignored while an action runs, and the reverse', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();

    final forget = _forgetA(archive);
    await archive.settle();
    expect(
      await archive.controller.clear(accountId: _account),
      ArchiveActionResult.ignored,
    );
    archive.source.gate!.complete();
    await forget;
    archive.source.gate = Completer();

    final clear = archive.controller.clear(accountId: _account);
    await archive.settle();
    expect(await _rejoinA(archive), ArchiveActionResult.ignored);
    archive.source.gate!.complete();
    await clear;
  });

  test('a clear stops when the account changes midway', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();

    final clear = archive.controller.clear(accountId: _account);
    await archive.settle();
    await archive.switchAccount();
    archive.source.gate!.complete();

    expect(await clear, ArchiveActionResult.ignored);
    expect(archive.source.calls.where((call) => call.startsWith('forget')), [
      'forget !a',
    ]);
  });
}

void _retryTests() {
  test('a retry while an action runs does nothing', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();
    final readsBefore = archive.source.serverReads;

    final pending = _forgetA(archive);
    await archive.settle();
    archive.controller.retry();
    await archive.settle();

    expect(archive.source.serverReads, readsBefore);
    archive.source.gate!.complete();
    await pending;
  });

  test('a retry when idle reads the archive again', () async {
    final archive = await _loaded();
    final readsBefore = archive.source.serverReads;

    archive.controller.retry();
    await archive.settle();

    expect(archive.source.serverReads, readsBefore + 1);
  });

  test('rooms of the next account never show under the previous one', () async {
    final archive = await _loaded();
    await _forgetA(archive);
    expect(archive.shown, ['!b', '!c']);
    archive.source.records = [
      for (final id in ['!a', '!b', '!c']) ArchiveEntry(roomId: id),
    ];

    await archive.switchAccount();

    expect(archive.state.removedRoomIds, isEmpty);
    expect(archive.shown, ['!a', '!b', '!c']);
  });
}

void _lifecycleTests() {
  test('an action finishing after the controller is gone is ignored', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();

    final forget = _forgetA(archive);
    await archive.settle();
    archive.container.dispose();
    archive.source.gate!.complete();

    expect(await forget, ArchiveActionResult.ignored);
  });

  test('a clear finishing after the controller is gone is ignored', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();

    final clear = archive.controller.clear(accountId: _account);
    await archive.settle();
    archive.container.dispose();
    archive.source.gate!.complete();

    expect(await clear, ArchiveActionResult.ignored);
  });

  test('a room that comes back after it was gone shows again', () async {
    final archive = await _loaded();
    await _forgetA(archive);
    archive.source.records = [const ArchiveEntry(roomId: '!b')];
    archive.source.changes.add(null);
    await archive.settle();
    expect(archive.state.removedRoomIds, isEmpty);

    archive.source.records = [
      for (final id in ['!a', '!b']) ArchiveEntry(roomId: id),
    ];
    archive.source.changes.add(null);
    await archive.settle();

    expect(archive.shown, ['!a', '!b']);
  });

  test(
    'a clear of the previous account leaves the next clear running',
    () async {
      final archive = await _loaded();
      archive.source.gate = Completer();
      final previousGate = archive.source.gate!;
      final previous = archive.controller.clear(accountId: _account);
      await archive.settle();

      await archive.switchAccount();
      archive.source.gate = Completer();
      final next = archive.controller.clear(accountId: '@other:example.org');
      await archive.settle();
      previousGate.complete();
      await previous;

      expect(archive.state.isClearing, isTrue);
      archive.source.gate!.complete();
      await next;
      expect(archive.state.isClearing, isFalse);
    },
  );
}

Future<ArchiveActionResult> _clearAll(_Archive archive) =>
    archive.controller.clear(accountId: _account);

final List<(String, _Run, _Run)> _refusedPairs = [
  ('a rejoin while the same room rejoins', _rejoinA, _rejoinA),
  ('a forget while the same room rejoins', _rejoinA, _forgetA),
  ('a clear while a room rejoins', _rejoinA, _clearAll),
  ('a rejoin while the same room is forgotten', _forgetA, _rejoinA),
  ('a forget while the same room is forgotten', _forgetA, _forgetA),
  ('a clear while a room is forgotten', _forgetA, _clearAll),
  ('a rejoin while a clear runs', _clearAll, _rejoinA),
  ('a forget while a clear runs', _clearAll, _forgetA),
  ('a second clear while a clear runs', _clearAll, _clearAll),
];

void _pairTests() {
  for (final (name, first, second) in _refusedPairs) {
    test('$name is ignored and leaves the first untouched', () async {
      final archive = await _loaded();
      archive.source.gate = Completer();

      final running = first(archive);
      await archive.settle();
      final callsWhileRunning = [...archive.source.calls];
      final refused = await second(archive);
      archive.source.gate!.complete();
      final finished = await running;
      await archive.settle();

      expect(refused, ArchiveActionResult.ignored);
      expect(finished, ArchiveActionResult.done);
      expect(
        archive.source.calls.take(callsWhileRunning.length),
        callsWhileRunning,
      );
      expect(archive.state.isBusy, isFalse);
      expect(archive.shown, isNot(contains('!a')));
    });
  }
}

void _afterFailureAndSnapshotTests() {
  test('a clear that failed leaves the next action free', () async {
    final archive = await _loaded();
    archive.source
      ..forgetError = _failed
      ..failingForgets.add('!a');

    expect(await _clearAll(archive), ArchiveActionResult.failed);
    archive.source.failingForgets.clear();
    archive.source.forgetError = null;

    expect(await _rejoinA(archive), ArchiveActionResult.done);
    expect(archive.state.isBusy, isFalse);
  });

  test('a snapshot while an action runs keeps the row locked', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();

    final forget = _forgetA(archive);
    await archive.settle();
    archive.source.changes.add(null);
    await archive.settle();

    expect(archive.state.pendingRoomIds, {'!a'});
    archive.source.gate!.complete();
    await forget;
  });
}

void _parallelTests() {
  test('another room can rejoin while one is forgotten', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();

    final forget = _forgetA(archive);
    final rejoin = archive.controller.rejoin('!b', accountId: _account);
    await archive.settle();
    expect(archive.state.pendingRoomIds, {'!a', '!b'});
    archive.source.gate!.complete();

    expect(await forget, ArchiveActionResult.done);
    expect(await rejoin, ArchiveActionResult.done);
    expect(archive.state.pendingRoomIds, isEmpty);
    expect(archive.shown, ['!c']);
  });

  test('a retry while a clear runs does nothing', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();
    final readsBefore = archive.source.serverReads;

    final clear = _clearAll(archive);
    await archive.settle();
    archive.controller.retry();
    await archive.settle();

    expect(archive.source.serverReads, readsBefore);
    archive.source.gate!.complete();
    await clear;
  });

  test('a room still in the snapshot stays hidden after its rejoin', () async {
    final archive = await _loaded();
    await _rejoinA(archive);
    archive.source.records = [
      for (final id in ['!a', '!b', '!c', '!d']) ArchiveEntry(roomId: id),
    ];
    archive.source.changes.add(null);
    await archive.settle();

    expect(archive.shown, ['!b', '!c', '!d']);
  });
}

void _returnedRoomTests() {
  for (final (name, run) in [
    ('rejoined', _rejoinA),
    ('forgotten', _forgetA),
    ('cleared', _clearAll),
  ]) {
    test('a room $name after the sync dropped it shows when it is left '
        'again', () async {
      final archive = await _loaded();
      archive.source.gate = Completer();
      final running = run(archive);
      await archive.settle();
      archive.source.records = [];
      archive.source.changes.add(null);
      await archive.settle();
      archive.source.gate!.complete();
      expect(await running, ArchiveActionResult.done);

      archive.source.records = [const ArchiveEntry(roomId: '!a')];
      archive.source.changes.add(null);
      await archive.settle();

      expect(archive.shown, ['!a']);
    });
  }
}

void _reloadTests() {
  test('an action ending while the list reloads is ignored', () async {
    final archive = await _loaded();
    archive.source.gate = Completer();

    final forget = _forgetA(archive);
    await archive.settle();
    archive.source.recordsGate = Completer();
    archive.container.invalidate(archiveSnapshotProvider);
    await archive.settle();
    archive.source.gate!.complete();

    expect(await forget, ArchiveActionResult.ignored);
    expect(archive.state.removedRoomIds, isEmpty);
    archive.source.recordsGate!.complete();
    await archive.settle();
  });
}

void _staleActionTests() {
  test(
    'an action of the previous account leaves the next one pending',
    () async {
      final archive = await _loaded();
      archive.source.gate = Completer();
      final previousGate = archive.source.gate!;
      final previous = _forgetA(archive);
      await archive.settle();

      await archive.switchAccount();
      archive.source.gate = Completer();
      final next = archive.controller.forget(
        '!a',
        accountId: '@other:example.org',
      );
      await archive.settle();
      previousGate.complete();
      await previous;

      expect(archive.state.pendingRoomIds, {'!a'});
      archive.source.gate!.complete();
      await next;
      expect(archive.state.pendingRoomIds, isEmpty);
    },
  );
}

void main() {
  group('archive controller', () {
    _outcomeTests();
    _concurrencyTests();
    _clearTests();
    _clearFailureTests();
    _retryTests();
    _lifecycleTests();
    _staleActionTests();
    _reloadTests();
    _returnedRoomTests();
    _pairTests();
    _afterFailureAndSnapshotTests();
    _parallelTests();
  });
}
