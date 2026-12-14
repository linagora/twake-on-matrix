import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/app_update/entities/installed_app.dart';
import 'package:twake_chat/domain/app_update/entities/store_release.dart';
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

void main() {
  group('the rule', () {
    test('execute_whenTheStoreHasANewerMinor_forcesTheUpdate', () async {
      final repository = FakeAppUpdateRepository();

      final update = await CheckForcedUpdateUseCase(repository).execute();

      expect(update?.version, '3.1.0');
    });

    test('execute_whenTheStoreHasOnlyANewerPatch_forcesNothing', () async {
      final repository = FakeAppUpdateRepository(
        release: const StoreRelease(version: '3.0.9'),
      );

      expect(await CheckForcedUpdateUseCase(repository).execute(), isNull);
    });

    test('execute_whenTheStoreHasNoAnswer_forcesNothing', () async {
      final repository = FakeAppUpdateRepository(release: null);

      expect(await CheckForcedUpdateUseCase(repository).execute(), isNull);
    });

    test('execute_whenTheStoreHasAMalformedVersion_forcesNothing', () async {
      final repository = FakeAppUpdateRepository(
        release: const StoreRelease(version: '3.1.garbage'),
      );

      expect(await CheckForcedUpdateUseCase(repository).execute(), isNull);
    });

    test('openStore_opensTheStoreOfTheRepository', () async {
      final repository = FakeAppUpdateRepository();
      final update = await CheckForcedUpdateUseCase(repository).execute();

      await update!.openStore();

      expect(repository.opened, 1);
    });
  });

  group('a user who cannot get the update is never blocked', () {
    const cannotInstall = [
      ('15.8.1', '16.0'), // iOS: the store build needs a newer iOS
      ('16.0', '16.1'),
      ('8.1.0', '9'), // a shorter version is padded with zeros
    ];
    for (final (device, needs) in cannotInstall) {
      test('execute_whenTheStoreNeedsOs${needs}ButTheDeviceHas${device}_'
          'forcesNothing', () async {
        final repository = FakeAppUpdateRepository(
          installed: _app(osVersion: device),
          release: StoreRelease(version: '3.1.0', minimumOsVersion: needs),
        );

        expect(await CheckForcedUpdateUseCase(repository).execute(), isNull);
      });
    }

    const canInstall = [('16.0', '16.0'), ('17.2.1', '16.0'), ('16.1', '16')];
    for (final (device, needs) in canInstall) {
      test('execute_whenTheStoreNeedsOs${needs}AndTheDeviceHas${device}_'
          'forcesTheUpdate', () async {
        final repository = FakeAppUpdateRepository(
          installed: _app(osVersion: device),
          release: StoreRelease(version: '3.1.0', minimumOsVersion: needs),
        );

        final update = await CheckForcedUpdateUseCase(repository).execute();

        expect(update?.version, '3.1.0');
      });
    }

    test('execute_whenTheStoreStatesNoMinimumOs_forcesTheUpdate', () async {
      final repository = FakeAppUpdateRepository(
        installed: _app(osVersion: '8.1.0'),
      );

      final update = await CheckForcedUpdateUseCase(repository).execute();

      expect(update?.version, '3.1.0');
    });

    test(
      'execute_whenTheAppIsNotFromTheStore_forcesNothingAndAsksNoStore',
      () async {
        // The APK of a GitHub release: its Play button leads nowhere.
        final repository = FakeAppUpdateRepository(
          installed: _app(isFromStore: false),
        );

        final update = await CheckForcedUpdateUseCase(repository).execute();

        expect(update, isNull);
        expect(repository.lookups, 0);
      },
    );
  });

  group('at most one store check an hour', () {
    late DateTime now;
    setUp(() => now = DateTime.utc(2026, 12, 12, 9));

    test('execute_withinTheHour_asksTheStoreOnceAndKeepsTheAnswer', () async {
      final repository = FakeAppUpdateRepository();
      final useCase = CheckForcedUpdateUseCase(repository, now: () => now);

      final first = await useCase.execute();
      now = now.add(const Duration(minutes: 59));
      final second = await useCase.execute();

      expect(repository.lookups, 1);
      expect(first?.version, '3.1.0');
      expect(second?.version, '3.1.0');
    });

    test('execute_afterTheHour_asksTheStoreAgain', () async {
      final repository = FakeAppUpdateRepository();
      final useCase = CheckForcedUpdateUseCase(repository, now: () => now);
      await useCase.execute();

      now = now.add(const Duration(hours: 1));
      await useCase.execute();

      expect(repository.lookups, 2);
    });

    test(
      'execute_whenTheNewCheckFindsNothing_theUpdateIsNoMoreForced',
      () async {
        final repository = FakeAppUpdateRepository();
        final useCase = CheckForcedUpdateUseCase(repository, now: () => now);
        expect((await useCase.execute())?.version, '3.1.0');

        repository.release = null; // the store cannot be reached
        now = now.add(const Duration(hours: 1));

        expect(await useCase.execute(), isNull);
      },
    );

    test('execute_whenTheStoreLookupFails_theNextCallTriesAgain', () async {
      final repository = FakeAppUpdateRepository()
        ..lookupError = Exception('offline');
      final useCase = CheckForcedUpdateUseCase(repository, now: () => now);
      await expectLater(useCase.execute(), throwsException);

      repository.lookupError = null;

      expect((await useCase.execute())?.version, '3.1.0');
      expect(repository.lookups, 2);
    });

    test(
      'execute_whenTheStoreHasNoAnswer_theNextCallAsksAgainAtOnce',
      () async {
        final repository = FakeAppUpdateRepository(release: null);
        final useCase = CheckForcedUpdateUseCase(repository, now: () => now);
        expect(await useCase.execute(), isNull);

        repository.release = const StoreRelease(version: '3.1.0');
        now = now.add(const Duration(minutes: 1));

        expect((await useCase.execute())?.version, '3.1.0');
        expect(repository.lookups, 2);
      },
    );

    test('execute_whenTheStoreAnswered_theAnswerIsKeptTheHour', () async {
      final repository = FakeAppUpdateRepository(
        release: const StoreRelease(version: '3.0.9'),
      );
      final useCase = CheckForcedUpdateUseCase(repository, now: () => now);
      await useCase.execute();

      now = now.add(const Duration(minutes: 59));
      await useCase.execute();

      expect(repository.lookups, 1);
    });
  });

  group('the switch of the server', () {
    late DateTime now;
    setUp(() => now = DateTime.utc(2026, 12, 12, 9));

    test('execute_whenTheServerTurnedTheUpdateOff_forcesNothing', () async {
      final repository = FakeAppUpdateRepository()..isOn = false;

      expect(await CheckForcedUpdateUseCase(repository).execute(), isNull);
    });

    test(
      'execute_whenTheServerTurnsItOffWithinTheHour_liftsTheBlock',
      () async {
        final repository = FakeAppUpdateRepository();
        final useCase = CheckForcedUpdateUseCase(repository, now: () => now);
        expect((await useCase.execute())?.version, '3.1.0');

        repository.isOn = false;
        now = now.add(const Duration(minutes: 10));

        expect(await useCase.execute(), isNull);
        expect(repository.lookups, 1, reason: 'the store is not asked again');
      },
    );

    test('execute_whenTheServerTurnsItBackOn_blocksAgain', () async {
      final repository = FakeAppUpdateRepository()..isOn = false;
      final useCase = CheckForcedUpdateUseCase(repository, now: () => now);
      expect(await useCase.execute(), isNull);

      repository.isOn = true;

      expect((await useCase.execute())?.version, '3.1.0');
    });

    test('execute_whenNoUpdateWouldBlock_readsNoWellKnown', () async {
      final repository = FakeAppUpdateRepository(
        release: const StoreRelease(version: '3.0.9'),
      );
      await CheckForcedUpdateUseCase(repository).execute();

      final notFromStore = FakeAppUpdateRepository(
        installed: _app(isFromStore: false),
      );
      await CheckForcedUpdateUseCase(notFromStore).execute();

      final noAnswer = FakeAppUpdateRepository(release: null);
      await CheckForcedUpdateUseCase(noAnswer).execute();

      expect(
        [repository, notFromStore, noAnswer].map((r) => r.switchReads),
        everyElement(0),
      );
    });
  });
}
