import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/app_update/entities/installed_app.dart';
import 'package:twake_chat/domain/app_update/entities/store_release.dart';
import 'package:twake_chat/domain/app_update/entities/store_update.dart';
import 'package:twake_chat/domain/app_update/usecases/check_forced_update_usecase.dart';

import '../fake_app_update_repository.dart';

InstalledApp _app({
  String version = '3.0.0',
  String osVersion = '17.0',
  bool isFromStore = true,
}) => InstalledApp(
  version: version,
  osVersion: osVersion,
  isFromStore: isFromStore,
);

/// A store that answers when the test says so.
class _SlowStore extends FakeAppUpdateRepository {
  final answer = Completer<void>();

  @override
  Future<StoreRelease?> storeRelease() async {
    await answer.future;
    return super.storeRelease();
  }
}

/// A use case with a clock the test moves.
class _Rig {
  _Rig([FakeAppUpdateRepository? repository])
    : repository = repository ?? FakeAppUpdateRepository() {
    useCase = CheckForcedUpdateUseCase(this.repository, now: () => now);
  }

  final FakeAppUpdateRepository repository;
  late final CheckForcedUpdateUseCase useCase;
  var now = DateTime.utc(2026, 12, 12, 9);

  void wait(Duration duration) => now = now.add(duration);

  Future<String?> version() async => (await useCase.execute())?.version;
}

Future<StoreUpdate?> _check(FakeAppUpdateRepository repository) =>
    CheckForcedUpdateUseCase(repository).execute();

/// The check of a device with [device] as OS when the store needs [needs].
Future<StoreUpdate?> _checkOs(String device, String? needs) => _check(
  FakeAppUpdateRepository(
    installed: _app(osVersion: device),
    release: StoreRelease(version: '3.1.0', minimumOsVersion: needs),
  ),
);

List<Future<StoreUpdate?>> _twoCalls(CheckForcedUpdateUseCase useCase) => [
  useCase.execute(),
  useCase.execute(),
];

/// Lets the calls reach the store, then the store answers.
Future<void> _answer(_SlowStore store) async {
  await pumpEventQueue();
  store.answer.complete();
}

void _ruleTests() {
  group('the rule', () {
    test('execute_whenTheStoreHasANewerMinor_forcesTheUpdate', () async {
      final update = await _check(FakeAppUpdateRepository());

      expect(update?.version, '3.1.0');
    });

    const forcesNothing = <String, StoreRelease?>{
      'execute_whenTheStoreHasOnlyANewerPatch_forcesNothing': StoreRelease(
        version: '3.0.9',
      ),
      'execute_whenTheStoreHasNoAnswer_forcesNothing': null,
      'execute_whenTheStoreHasAMalformedVersion_forcesNothing': StoreRelease(
        version: '3.1.garbage',
      ),
    };
    for (final MapEntry(key: name, value: release) in forcesNothing.entries) {
      test(name, () async {
        expect(await _check(FakeAppUpdateRepository(release: release)), isNull);
      });
    }

    test('openStore_opensTheStoreOfTheRepository', () async {
      final repository = FakeAppUpdateRepository();
      final update = await _check(repository);

      await update!.openStore();

      expect(repository.opened, 1);
    });
  });
}

void _osTests() {
  group('a user who cannot get the update is never blocked', () {
    const cannotInstall = [
      ('15.8.1', '16.0'), // iOS: the store build needs a newer iOS
      ('16.0', '16.1'),
      ('8.1.0', '9'), // a shorter version is padded with zeros
    ];
    for (final (device, needs) in cannotInstall) {
      test('execute_whenTheStoreNeedsOs${needs}ButTheDeviceHas${device}_'
          'forcesNothing', () async {
        expect(await _checkOs(device, needs), isNull);
      });
    }

    const canInstall = [('16.0', '16.0'), ('17.2.1', '16.0'), ('16.1', '16')];
    for (final (device, needs) in canInstall) {
      test('execute_whenTheStoreNeedsOs${needs}AndTheDeviceHas${device}_'
          'forcesTheUpdate', () async {
        expect((await _checkOs(device, needs))?.version, '3.1.0');
      });
    }

    test('execute_whenTheStoreStatesNoMinimumOs_forcesTheUpdate', () async {
      expect((await _checkOs('8.1.0', null))?.version, '3.1.0');
    });

    test(
      'execute_whenTheAppIsNotFromTheStore_forcesNothingAndAsksNoStore',
      () async {
        // The APK of a GitHub release: its Play button leads nowhere.
        final repository = FakeAppUpdateRepository(
          installed: _app(isFromStore: false),
        );

        final update = await _check(repository);

        expect(update, isNull);
        expect(repository.lookups, 0);
      },
    );
  });
}

void _hourTests() {
  group('at most one store check an hour', () {
    test('execute_withinTheHour_asksTheStoreOnceAndKeepsTheAnswer', () async {
      final rig = _Rig();

      final first = await rig.version();
      rig.wait(const Duration(minutes: 59));
      final second = await rig.version();

      expect(rig.repository.lookups, 1);
      expect(first, '3.1.0');
      expect(second, '3.1.0');
    });

    test('execute_afterTheHour_asksTheStoreAgain', () async {
      final rig = _Rig();
      await rig.version();

      rig.wait(const Duration(hours: 1));
      await rig.version();

      expect(rig.repository.lookups, 2);
    });

    test('execute_whenTheNewCheckFindsNothing_theUpdateIsNoMoreForced', () {
      return _newCheckFindsNothing();
    });

    test('execute_whenTheStoreLookupFails_theNextCallTriesAgain', () async {
      final rig = _Rig(FakeAppUpdateRepository()..lookupError = Exception('x'));
      await expectLater(rig.useCase.execute(), throwsException);

      rig.repository.lookupError = null;

      expect(await rig.version(), '3.1.0');
      expect(rig.repository.lookups, 2);
    });

    test(
      'execute_whenTheStoreHasNoAnswer_theNextCallAsksAgainAtOnce',
      () async {
        final rig = _Rig(FakeAppUpdateRepository(release: null));
        expect(await rig.version(), isNull);

        rig.repository.release = const StoreRelease(version: '3.1.0');
        rig.wait(const Duration(minutes: 1));

        expect(await rig.version(), '3.1.0');
        expect(rig.repository.lookups, 2);
      },
    );

    test('execute_whenTheStoreAnswered_theAnswerIsKeptTheHour', () async {
      final rig = _Rig(
        FakeAppUpdateRepository(release: const StoreRelease(version: '3.0.9')),
      );
      await rig.version();

      rig.wait(const Duration(minutes: 59));
      await rig.version();

      expect(rig.repository.lookups, 1);
    });
  });
}

Future<void> _newCheckFindsNothing() async {
  final rig = _Rig();
  expect(await rig.version(), '3.1.0');

  rig.repository.release = null; // the store cannot be reached
  rig.wait(const Duration(hours: 1));

  expect(await rig.version(), isNull);
}

void _switchTests() {
  group('the switch of the server', () {
    test('execute_whenTheServerTurnedTheUpdateOff_forcesNothing', () async {
      final rig = _Rig(FakeAppUpdateRepository()..isOn = false);

      expect(await rig.version(), isNull);
    });

    test(
      'execute_whenTheServerTurnsItOffWithinTheHour_liftsTheBlock',
      () async {
        final rig = _Rig();
        expect(await rig.version(), '3.1.0');

        rig.repository.isOn = false;
        rig.wait(const Duration(minutes: 10));

        expect(await rig.version(), isNull);
        expect(rig.repository.lookups, 1, reason: 'the store is not asked');
      },
    );

    test('execute_whenTheServerTurnsItBackOn_blocksAgain', () async {
      final rig = _Rig(FakeAppUpdateRepository()..isOn = false);
      expect(await rig.version(), isNull);

      rig.repository.isOn = true;

      expect(await rig.version(), '3.1.0');
    });

    test('execute_whenNoUpdateWouldBlock_readsNoWellKnown', () async {
      final rigs = [
        _Rig(
          FakeAppUpdateRepository(
            release: const StoreRelease(version: '3.0.9'),
          ),
        ),
        _Rig(FakeAppUpdateRepository(installed: _app(isFromStore: false))),
        _Rig(FakeAppUpdateRepository(release: null)),
      ];
      for (final rig in rigs) {
        await rig.version();
      }

      expect(rigs.map((r) => r.repository.switchReads), everyElement(0));
    });
  });
}

void _pendingTests() {
  group('two calls while the store is being asked', () {
    test('execute_whileTheStoreLookupIsPending_asksTheStoreOnce', () async {
      final store = _SlowStore();
      final calls = _twoCalls(CheckForcedUpdateUseCase(store));
      await _answer(store);

      expect((await calls[0])?.version, '3.1.0');
      expect((await calls[1])?.version, '3.1.0');
      expect(store.lookups, 1);
    });

    test(
      'execute_whileTheStoreLookupIsPending_readsTheSwitchForEachCall',
      () async {
        final store = _SlowStore();
        final calls = _twoCalls(CheckForcedUpdateUseCase(store));
        store.isOn = false; // the server turns it off before the answer
        await _answer(store);

        expect(await calls[0], isNull);
        expect(await calls[1], isNull);
        expect(store.switchReads, 2);
      },
    );

    test('execute_whenThePendingLookupFails_bothFailAndTheNextAsksAgain', () {
      return _pendingLookupFails();
    });

    test('execute_whenThePendingLookupHasNoAnswer_theNextAsksAgain', () async {
      final store = _SlowStore()..release = null;
      final useCase = CheckForcedUpdateUseCase(store);
      final calls = _twoCalls(useCase);
      await _answer(store);
      expect(await Future.wait(calls), [isNull, isNull]);
      store.release = const StoreRelease(version: '3.1.0');

      expect((await useCase.execute())?.version, '3.1.0');
      expect(store.lookups, 2);
    });
  });
}

Future<void> _pendingLookupFails() async {
  final store = _SlowStore()..lookupError = Exception('offline');
  final useCase = CheckForcedUpdateUseCase(store);
  final failures = _twoCalls(
    useCase,
  ).map((call) => expectLater(call, throwsException)).toList();
  await _answer(store);
  await Future.wait(failures);
  store.lookupError = null;

  expect((await useCase.execute())?.version, '3.1.0');
  expect(store.lookups, 2);
}

void main() {
  _ruleTests();
  _osTests();
  _hourTests();
  _switchTests();
  _pendingTests();
}
