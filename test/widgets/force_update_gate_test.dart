import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart' show Client;
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/data/app_update/forced_store_update.provider.dart';
import 'package:twake_chat/data/app_update/repositories/app_update_repository_impl.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_update/entities/installed_app.dart';
import 'package:twake_chat/domain/app_update/entities/store_release.dart';
import 'package:twake_chat/domain/app_update/entities/store_update.dart';
import 'package:twake_chat/domain/app_update/usecases/check_forced_update_usecase.dart';
import 'package:twake_chat/domain/app_update/usecases/check_forced_update_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/force_update_gate.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

import '../domain/app_update/fake_app_update_repository.dart';
import '../fake_client.dart' show MockDatabase;

const _childKey = Key('app-child');

Client? _nobody() => null;

/// Each homeserver has its own switch: only the account `on` has it on.
class _SwitchOfTheActiveAccount extends FakeAppUpdateRepository {
  _SwitchOfTheActiveAccount(this._active, {required this.on});

  final Client? Function() _active;
  final String on;

  @override
  Future<bool> isForcedUpdateOn() async => _active()?.clientName == on;
}

Future<void> _pump(
  WidgetTester tester,
  Future<StoreUpdate?> Function() result,
) => _pumpWith(tester, [
  forcedStoreUpdateProvider.overrideWith((ref) => result()),
]);

Future<void> _pumpWith(
  WidgetTester tester,
  List<Override> overrides, {
  double textScale = 1,

  /// The account on screen; nobody is signed in unless the test says so.
  Client? Function() active = _nobody,
}) async {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      activeMatrixClientProvider.overrideWith((ref) => active()),
      ...overrides,
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          L10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: LocalizationService.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const ForceUpdateGate(child: SizedBox(key: _childKey)),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void _resume(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

L10n _l10n(WidgetTester tester) =>
    L10n.of(tester.element(find.byType(ForceUpdateGate)))!;

void _showsTheGateTests() {
  testWidgets('no forced update: the app is shown, no update screen', (
    tester,
  ) async {
    await _pump(tester, () async => null);

    expect(find.byKey(_childKey), findsOneWidget);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsNothing);
  });

  testWidgets('forced update: the app is replaced by the update screen', (
    tester,
  ) async {
    await _pump(
      tester,
      () async => StoreUpdate(version: '3.1.0', openStore: () async {}),
    );

    final l10n = _l10n(tester);
    expect(find.byKey(_childKey), findsNothing);
    expect(find.text(l10n.forceUpdateTitle), findsOneWidget);
    expect(find.text(l10n.forceUpdateMessage('3.1.0')), findsOneWidget);
    expect(find.text(l10n.forceUpdateButton), findsOneWidget);
  });

  testWidgets('the Update button opens the store once', (tester) async {
    var opened = 0;
    await _pump(
      tester,
      () async =>
          StoreUpdate(version: '3.1.0', openStore: () async => opened++),
    );

    await tester.tap(find.text(_l10n(tester).forceUpdateButton));
    await tester.pump();

    expect(opened, 1);
  });
}

void _keepsTheAppTests() {
  testWidgets('store check failing never blocks the app', (tester) async {
    await _pump(tester, () async => throw Exception('store unreachable'));

    expect(find.byKey(_childKey), findsOneWidget);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsNothing);
  });

  testWidgets('store check still running does not hide the app', (
    tester,
  ) async {
    await _pump(tester, () => Completer<StoreUpdate?>().future);

    expect(find.byKey(_childKey), findsOneWidget);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsNothing);
  });

  testWidgets('Android back does not reveal the app', (tester) async {
    await _pump(
      tester,
      () async => StoreUpdate(version: '3.1.0', openStore: () async {}),
    );

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(find.byKey(_childKey), findsNothing);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsOneWidget);
  });
}

void _resumeTests() {
  testWidgets('the store is checked again when the app resumes', (
    tester,
  ) async {
    var checks = 0;
    await _pump(tester, () async {
      checks++;
      return null;
    });
    expect(checks, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(checks, 2);
  });

  testWidgets('the gate stays visible while a new check runs on resume', (
    tester,
  ) async {
    var checks = 0;
    final second = Completer<StoreUpdate?>();
    await _pump(tester, () {
      checks++;
      return checks == 1
          ? Future.value(StoreUpdate(version: '3.1.0', openStore: () async {}))
          : second.future;
    });
    expect(find.text(_l10n(tester).forceUpdateTitle), findsOneWidget);

    _resume(tester);
    await tester.pump();
    await tester.pump();

    expect(checks, 2);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsOneWidget);
    expect(find.byKey(_childKey), findsNothing);
  });
}

void _hourOnResumeTests() {
  testWidgets('the gate goes away when the new check returns null', (
    tester,
  ) async {
    var checks = 0;
    await _pump(tester, () async {
      checks++;
      return checks == 1
          ? StoreUpdate(version: '3.1.0', openStore: () async {})
          : null;
    });
    expect(find.text(_l10n(tester).forceUpdateTitle), findsOneWidget);

    _resume(tester);
    await tester.pump();
    await tester.pump();

    expect(find.byKey(_childKey), findsOneWidget);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsNothing);
  });

  testWidgets('resuming twice within the hour asks the store once', (
    tester,
  ) async {
    final repository = FakeAppUpdateRepository();
    var now = DateTime.utc(2026, 12, 12, 9);
    await _pumpWith(tester, [
      checkForcedUpdateUseCaseProvider.overrideWithValue(
        CheckForcedUpdateUseCase(repository, now: () => now),
      ),
    ]);
    expect(repository.lookups, 1);

    for (final minutes in [10, 20]) {
      now = now.add(Duration(minutes: minutes));
      _resume(tester);
      await tester.pump();
      await tester.pump();
    }

    expect(repository.lookups, 1);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsOneWidget);
  });

  testWidgets('resuming after the hour asks the store again', (tester) async {
    final repository = FakeAppUpdateRepository();
    var now = DateTime.utc(2026, 12, 12, 9);
    await _pumpWith(tester, [
      checkForcedUpdateUseCaseProvider.overrideWithValue(
        CheckForcedUpdateUseCase(repository, now: () => now),
      ),
    ]);

    now = now.add(const Duration(hours: 1, minutes: 1));
    repository.release = null;
    _resume(tester);
    await tester.pump();
    await tester.pump();

    expect(repository.lookups, 2);
    expect(find.byKey(_childKey), findsOneWidget);
  });
}

void _serverAndDeviceTests() {
  testWidgets('the server turning the update off lifts the gate on resume', (
    tester,
  ) async {
    final repository = FakeAppUpdateRepository();
    var now = DateTime.utc(2026, 12, 12, 9);
    await _pumpWith(tester, [
      checkForcedUpdateUseCaseProvider.overrideWithValue(
        CheckForcedUpdateUseCase(repository, now: () => now),
      ),
    ]);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsOneWidget);

    repository.isOn = false;
    now = now.add(const Duration(minutes: 10));
    _resume(tester);
    await tester.pump();
    await tester.pump();

    expect(repository.lookups, 1);
    expect(find.byKey(_childKey), findsOneWidget);
    expect(find.text(_l10n(tester).forceUpdateTitle), findsNothing);
  });

  testWidgets('a device that cannot install the store version is not gated', (
    tester,
  ) async {
    final repository = FakeAppUpdateRepository(
      installed: const InstalledApp(
        version: '3.0.0',
        osVersion: '15.8',
        isFromStore: true,
      ),
      release: const StoreRelease(version: '3.1.0', minimumOsVersion: '16.0'),
    );
    await _pumpWith(tester, [
      checkForcedUpdateUseCaseProvider.overrideWithValue(
        CheckForcedUpdateUseCase(repository),
      ),
    ]);

    expect(find.byKey(_childKey), findsOneWidget);
  });
}

void _accountChangeTests() {
  testWidgets('the account on screen changing checks again, without a resume', (
    tester,
  ) async {
    final accountA = Client('A', database: MockDatabase());
    final accountB = Client('B', database: MockDatabase());
    var active = accountA;
    await _pumpWith(tester, [
      appUpdateRepositoryProvider.overrideWith(
        (ref) => _SwitchOfTheActiveAccount(
          () => ref.read(activeMatrixClientProvider),
          on: 'B',
        ),
      ),
    ], active: () => active);
    expect(find.byKey(_childKey), findsOneWidget, reason: 'A has it off');

    active = accountB;
    ProviderScope.containerOf(
      tester.element(find.byType(ForceUpdateGate)),
    ).invalidate(activeMatrixClientProvider);
    await tester.pump();
    await tester.pump();

    expect(find.text(_l10n(tester).forceUpdateTitle), findsOneWidget);
    expect(find.byKey(_childKey), findsNothing);
  });
}

void _layoutTests() {
  group('layout of the gate', () {
    const cases = <(String, Size, double)>[
      ('portrait 375x667, text scale 3.12', Size(375, 667), 3.12),
      ('portrait 375x667, text scale 1', Size(375, 667), 1),
      ('landscape 667x375, text scale 1', Size(667, 375), 1),
      ('landscape 667x375, text scale 2', Size(667, 375), 2),
      ('landscape 667x375, text scale 3.12', Size(667, 375), 3.12),
    ];
    for (final (name, size, scale) in cases) {
      testWidgets('$name: no overflow and the Update button is reachable', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var opened = 0;
        await _pumpWith(tester, [
          forcedStoreUpdateProvider.overrideWith(
            (ref) async =>
                StoreUpdate(version: '3.1.0', openStore: () async => opened++),
          ),
        ], textScale: scale);
        final button = find.text(_l10n(tester).forceUpdateButton);

        expect(tester.takeException(), isNull);

        // Scrolled into view when the content is taller than the screen.
        await tester.ensureVisible(button);
        await tester.pump();
        final screen = Offset.zero & size;
        expect(screen.contains(tester.getRect(button).center), isTrue);
        await tester.tap(button);
        await tester.pump();

        expect(opened, 1);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

void main() {
  _showsTheGateTests();
  _keepsTheAppTests();
  _resumeTests();
  _hourOnResumeTests();
  _serverAndDeviceTests();
  _accountChangeTests();
  _layoutTests();

  group('above the navigator', () {
    Future<void> pumpAbove(
      WidgetTester tester,
      String Function() version,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            activeMatrixClientProvider.overrideWith((ref) => null),
            forcedStoreUpdateProvider.overrideWith(
              (ref) async =>
                  StoreUpdate(version: version(), openStore: () async {}),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: LocalizationService.supportedLocales,
            builder: (_, child) => ForceUpdateGate(child: child!),
            home: const SizedBox(key: _childKey),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_childKey), findsNothing);
    }

    testWidgets('a toast can be shown over the update screen', (tester) async {
      getIt.registerSingleton(ResponsiveUtils());
      addTearDown(getIt.reset);
      await pumpAbove(tester, () => '9.0.0');

      TwakeSnackBar.show(
        tester.element(find.byType(Scaffold)),
        'Saved to Drive',
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(TwakeToast, 'Saved to Drive'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('the update screen follows a newer version', (tester) async {
      var version = '9.0.0';
      await pumpAbove(tester, () => version);
      final l10n = _l10n(tester);
      expect(find.text(l10n.forceUpdateMessage('9.0.0')), findsOneWidget);

      version = '9.1.0';
      ProviderScope.containerOf(
        tester.element(find.byType(Scaffold)),
      ).invalidate(forcedStoreUpdateProvider);
      await tester.pumpAndSettle();

      expect(find.text(l10n.forceUpdateMessage('9.1.0')), findsOneWidget);
    });
  });
}
