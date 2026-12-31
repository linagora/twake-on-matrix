import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/dialog/confirmation_dialog_builder.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/providers/twake_supported_provider.dart';
import 'package:twake_chat/data/repository/call/call_repository.provider.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/call_state.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/data/repository/tom_configurations_repository_impl.provider.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';
import 'package:twake_chat/domain/exception/tom_configuration_not_found.dart';
import 'package:twake_chat/domain/model/tom_configurations.dart';
import 'package:twake_chat/domain/model/tom_server_information.dart';
import 'package:twake_chat/domain/repository/tom_configurations_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../../data/chat_backup/fake_key_backup.dart';
import '../../../domain/call/fake_call_repository.dart';
import '../../call/call_controller_test.dart' show summaryWithFoci;

/// A client with no user: the profile lookup is skipped, only the backup check
/// runs. Without [accountDataLoading] encryption is off and the check ends
/// without a result; with it the check waits on that future.
class _FakeClient extends Fake implements Client {
  @override
  Future<void>? accountDataLoading;

  @override
  bool get encryptionEnabled => accountDataLoading != null;

  @override
  String? get userID => null;

  // What the check reads once [accountDataLoading] completes: a synced client
  // with no keys, on a session nobody verified.
  @override
  Future<void>? get userDeviceKeysLoading => null;

  @override
  String? get prevBatch => 'batch';

  @override
  Encryption? get encryption => null;

  @override
  bool get isUnknownSession => true;

  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();
}

class _FakeMatrix extends Fake implements MatrixState {
  _FakeMatrix(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

/// Drives the real [Settings] screen on top of the fakes above.
class _SettingsScreen {
  _SettingsScreen(this.tester);

  final WidgetTester tester;

  Client? _active;
  late MatrixState _matrix;

  /// The failures sent to the app's failure report.
  final _failures = <Object>[];

  Future<void> pump(Client client) async {
    _active = client;
    _matrix = _FakeMatrix(client);
    await pumpScreen(const Settings());
  }

  Future<void> pumpScreen(Settings settings) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeMatrixClientProvider.overrideWith((ref) => _active),
          activeUserIdProvider.overrideWith(
            (ref) =>
                ref.watch(activeMatrixClientProvider) == null ? null : '@a:x',
          ),
          twakeSupportedProvider.overrideWithValue(false),
          reportFailureProvider.overrideWithValue(
            (error, _, _) => _failures.add(error),
          ),
        ],
        child: Provider<MatrixState>.value(
          value: _matrix,
          child: MaterialApp(
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: settings,
          ),
        ),
      ),
    );
  }

  /// The last logout drops the client while the screen is still mounted.
  Future<void> dropClient() async {
    _active = null;
    ProviderScope.containerOf(
      tester.element(find.byType(Settings)),
    ).invalidate(activeMatrixClientProvider);
    await tester.pump();
  }

  /// Starts a second backup check that waits on the returned completer, and
  /// expects the loading tile while it runs.
  ///
  /// What the check throws is read with [reported].
  Future<Completer<void>> startHeldCheck() async {
    final client = _FakeClient();
    await pump(client);
    await tester.pump();

    final accountData = Completer<void>();
    client.accountDataLoading = accountData.future;
    tester.state<SettingsController>(find.byType(Settings)).checkBootstrap();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    return accountData;
  }

  void expectSwitchOffAndNoLoadingTile() {
    final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(tile.value, isFalse);
    expect(tile.onChanged, isNull, reason: 'unknown state: no tap action');
    expect(find.byType(CircularProgressIndicator), findsNothing);
  }

  /// Closes the screen while a check is held, then ends the check, with
  /// [error] when given. Returns what the check threw.
  Future<List<Object>> closeDuringCheck([Object? error]) async {
    final accountData = await startHeldCheck();
    await tester.pumpWidget(const SizedBox());
    error == null ? accountData.complete() : accountData.completeError(error);
    await tester.pump();
    return reported();
  }

  /// What the check reported: the backup check reports a failure to the app's
  /// failure report, once. Nothing reaches the zone that started it nor the
  /// Flutter error report.
  List<Object> reported([List<Object> zoneErrors = const []]) {
    expect(zoneErrors, isEmpty, reason: 'no error escapes to the zone');
    expect(tester.takeException(), isNull, reason: 'no Flutter error');
    return [..._failures];
  }

  /// Starts a check on a screen that is already closed. Returns what it threw.
  Future<List<Object>> checkAfterClose() async {
    await pump(_FakeClient());
    final controller = tester.state<SettingsController>(find.byType(Settings));
    await tester.pumpWidget(const SizedBox());

    final errors = <Object>[];
    runZonedGuarded(controller.checkBootstrap, (e, _) => errors.add(e));
    await tester.pump();
    return reported(errors);
  }
}

/// The last account: its logout lands the app on the welcome page, so the
/// Settings page is gone before the logout flow ends.
class _LastAccountClient extends _FakeClient {
  _LastAccountClient(this.onLogout, this._backup);

  final void Function() onLogout;
  final FakeKeyBackup? _backup;

  @override
  Encryption? get encryption => _backup?.encryption;

  @override
  DatabaseApi get database => _backup!.database;

  @override
  String get clientName => 'last-account';

  // The race of the review: the app goes to the welcome page on the logged
  // out state, while the rest of the cleanup still runs, and ends once the
  // welcome page covers Settings and Settings is unmounted.
  @override
  Future<void> logout() async {
    onLogout();
    await Future<void>.delayed(const Duration(seconds: 1));
  }
}

/// The app with its router: Settings on top of a welcome page. Logging out
/// the last account goes to the welcome page, as `MatrixState` does, which
/// removes Settings and the dialogs shown above it.
class _LogoutFlow {
  _LogoutFlow(this.tester);

  final WidgetTester tester;

  /// The URLs the SSO sign-out opened in the browser.
  final opened = <String>[];

  /// The failures the logout reported.
  final failures = <Object>[];

  /// What the logout threw outside the flow: the router removes the loading
  /// dialog with Settings before the logout settles.
  final uncaught = <Object>[];

  late void Function() switchAccount;

  Future<void> logOut({
    String? loginType,
    String? authUrl,
    bool readFails = false,
    bool leaveWhileReading = false,
    bool dropActiveClientBeforeDialog = false,
    FakeCallRepository? callRepository,
    FakeKeyBackup? keyBackup,
    FakeKeyBackup? switchToWhileConfirming,
    Duration logoutFor = const Duration(seconds: 2),
  }) async {
    final configurations = ToMConfigurations(
      tomServerInformation: ToMServerInformation(),
      authUrl: authUrl,
      loginType: loginType,
    );
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const webAuth = MethodChannel('flutter_web_auth_2');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(webAuth, (call) async {
      if (call.method == 'authenticate') {
        opened.add((call.arguments as Map)['url'] as String);
        return 'twake://redirect';
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(webAuth, null));

    // As in the app: Settings lives under the rooms, the welcome page under
    // home, two separate trees with the desktop fade page.
    Page<void> page(Widget child) => CustomTransitionPage(
      child: child,
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    late final ProviderContainer container;
    Client? active;
    // The logout's loading dialog comes after the key backup's: drop the
    // active account when it is pushed, before it builds.
    final dropOnLoading = _OnSecondLoadingDialog(() {
      active = null;
      container.invalidate(activeMatrixClientProvider);
    });
    switchAccount = () {
      active = _FakeClient();
      container.invalidate(activeMatrixClientProvider);
    };
    final router = GoRouter(
      navigatorKey: TwakeApp.routerKey,
      observers: [if (dropActiveClientBeforeDialog) dropOnLoading],
      initialLocation: '/rooms/settings',
      routes: [
        GoRoute(
          path: '/rooms',
          pageBuilder: (_, _) => page(const Scaffold(body: Text('rooms'))),
          routes: [
            GoRoute(
              path: 'settings',
              pageBuilder: (_, _) => page(const Settings()),
            ),
          ],
        ),
        GoRoute(
          path: '/home/twakeWelcome',
          pageBuilder: (_, _) => page(const Scaffold(body: Text('welcome'))),
        ),
      ],
    );
    addTearDown(router.dispose);
    final client = _LastAccountClient(() {
      callRepository?.calls.add('client logout');
      router.go('/home/twakeWelcome');
    }, keyBackup);
    active = client;
    final readGate = leaveWhileReading ? Completer<void>() : null;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeMatrixClientProvider.overrideWith((ref) => active),
          activeUserIdProvider.overrideWith(
            (ref) =>
                ref.watch(activeMatrixClientProvider) == null ? null : '@a:x',
          ),
          twakeSupportedProvider.overrideWithValue(false),
          reportFailureProvider.overrideWithValue(
            (error, _, _) => failures.add(error),
          ),
          if (callRepository != null)
            callRepositoryProvider.overrideWithValue(callRepository),
          tomConfigurationsRepositoryProvider.overrideWithValue(
            _FakeToMConfigurationsRepository(
              {'@a:x': configurations},
              readFails: readFails,
              readGate: readGate,
            ),
          ),
        ],
        child: Provider<MatrixState>.value(
          value: _FakeMatrix(client),
          child: MaterialApp.router(
            routerConfig: router,
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    container = ProviderScope.containerOf(
      tester.element(find.byType(Settings)),
    );
    final l10n = L10n.of(tester.element(find.byType(Settings)))!;
    if (callRepository != null) {
      container
          .read(loginHomeserverSummaryProvider.notifier)
          .set(
            summaryWithFoci([
              {
                'type': 'livekit',
                'livekit_service_url': 'https://rtc.test/',
                'livekit_base_url': 'https://meet.test',
              },
            ]),
          );
      await container
          .read(callControllerProvider.notifier)
          .join('!room', isVideo: false);
      expect(container.read(callControllerProvider), isA<CallConnected>());
    }
    // The logout is an `async void` started by the tap, and the loading
    // dialog starts its own work while a frame builds: their errors reach
    // the zone of the taps and pumps below.
    await runZonedGuarded(() async {
      await tester.tap(find.text(l10n.logout));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      if (switchToWhileConfirming != null) {
        active = _LastAccountClient(() {}, switchToWhileConfirming);
        container.invalidate(activeMatrixClientProvider);
        await tester.pump();
      }
      // The confirmation dialog: its button carries the same label.
      await tester.tap(find.text(l10n.logout).last);
      if (readGate != null) {
        // The loading dialog is up and its work waits on the read.
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        router.go('/rooms');
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(find.byType(Settings), findsNothing);
        readGate.complete();
      }
      for (var i = 0; i < logoutFor.inMilliseconds ~/ 200; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }, (error, _) => uncaught.add(error));
  }
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.instance.reset());

  testWidgets('the loading tile shows while the check runs', (tester) async {
    await _SettingsScreen(tester).pump(_FakeClient());

    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump();
  });

  testWidgets('encryption disabled: the switch is off', (tester) async {
    await _SettingsScreen(tester).pump(_FakeClient());
    await tester.pump();
    await tester.pump();

    _SettingsScreen(tester).expectSwitchOffAndNoLoadingTile();
  });

  testWidgets('a failed check: an error, the switch is off', (tester) async {
    final error = StateError('account data');
    final screen = _SettingsScreen(tester);
    final accountData = await screen.startHeldCheck();

    accountData.completeError(error);
    await tester.pump();

    expect(screen.reported(), [error]);
    screen.expectSwitchOffAndNoLoadingTile();
  });

  testWidgets('a check that never ends: the switch is off', (tester) async {
    final screen = _SettingsScreen(tester);
    await screen.startHeldCheck();

    await tester.pump(SettingsController.backupCheckTimeout);
    await tester.pump();

    expect(screen.reported(), isEmpty);
    screen.expectSwitchOffAndNoLoadingTile();
  });

  testWidgets('disposed during a check: only its error', (tester) async {
    final error = StateError('account data');
    expect(await _SettingsScreen(tester).closeDuringCheck(error), [error]);
  });

  testWidgets('disposed during a check that ends: no error', (tester) async {
    expect(await _SettingsScreen(tester).closeDuringCheck(), isEmpty);
  });

  testWidgets('the client dropped while mounted: nothing is shown', (
    tester,
  ) async {
    final screen = _SettingsScreen(tester);
    await screen.pump(_FakeClient());
    await tester.pump();

    await screen.dropClient();

    expect(tester.takeException(), isNull);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('the client dropped while mounted: a check does nothing', (
    tester,
  ) async {
    final screen = _SettingsScreen(tester);
    await screen.pump(_FakeClient());
    await tester.pump();
    await screen.dropClient();

    final errors = <Object>[];
    runZonedGuarded(
      tester.state<SettingsController>(find.byType(Settings)).checkBootstrap,
      (e, _) => errors.add(e),
    );
    await tester.pump();

    expect(errors, isEmpty);
  });

  testWidgets('the client dropped while mounted: a widget update is safe', (
    tester,
  ) async {
    final screen = _SettingsScreen(tester);
    await screen.pump(_FakeClient());
    await tester.pump();
    await screen.dropClient();

    await screen.pumpScreen(Settings(bottomNavigationBar: Container()));

    expect(tester.takeException(), isNull);
  });

  testWidgets('a check started after dispose does nothing', (tester) async {
    expect(await _SettingsScreen(tester).checkAfterClose(), isEmpty);
  });

  group('logout from Settings with an SSO login', () {
    const authUrl = 'https://sso.example.com/oauth2/authorize';

    testWidgets('signs out at the SSO although Settings is already gone', (
      tester,
    ) async {
      final flow = _LogoutFlow(tester);

      await flow.logOut(loginType: LoginType.mLoginToken, authUrl: authUrl);

      expect(find.byType(Settings), findsNothing);
      expect(find.text('welcome'), findsOneWidget);
      expect(flow.opened, ['$authUrl?logout=1']);
      expect(flow.failures, isEmpty);
      expect(flow.uncaught, isEmpty);
    });

    testWidgets('a login without SSO opens no browser', (tester) async {
      final flow = _LogoutFlow(tester);

      await flow.logOut(authUrl: authUrl);

      expect(find.text('welcome'), findsOneWidget);
      expect(flow.opened, isEmpty);
    });

    testWidgets('logs out and signs out at the SSO when Settings is left '
        'while the configuration is read', (tester) async {
      final flow = _LogoutFlow(tester);

      await flow.logOut(
        loginType: LoginType.mLoginToken,
        authUrl: authUrl,
        leaveWhileReading: true,
      );

      expect(find.text('welcome'), findsOneWidget);
      expect(flow.opened, ['$authUrl?logout=1']);
    });

    testWidgets('logs out the account it started on when the active one '
        'goes before the dialog runs', (tester) async {
      final flow = _LogoutFlow(tester);

      await flow.logOut(
        loginType: LoginType.mLoginToken,
        authUrl: authUrl,
        dropActiveClientBeforeDialog: true,
      );

      expect(flow.uncaught, isNot(contains(isA<NoActiveClientException>())));
      expect(find.text('welcome'), findsOneWidget);
      expect(flow.opened, ['$authUrl?logout=1']);
    });

    testWidgets('logs out without the SSO sign-out when the configuration '
        'cannot be read', (tester) async {
      final flow = _LogoutFlow(tester);

      await flow.logOut(
        loginType: LoginType.mLoginToken,
        authUrl: authUrl,
        readFails: true,
      );

      expect(find.text('welcome'), findsOneWidget);
      expect(flow.opened, isEmpty);
    });
  });

  group('logout from Settings with keys to back up', () {
    Future<L10n> logOut(WidgetTester tester, FakeKeyBackup keyBackup) async {
      final flow = _LogoutFlow(tester);
      await flow.logOut(keyBackup: keyBackup);
      expect(flow.uncaught, isEmpty);
      return lookupL10n(const Locale('en'));
    }

    Future<void> choose(WidgetTester tester, Finder choice) async {
      await tester.tap(choice);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    testWidgets('says nothing when they are saved', (tester) async {
      final backup = FakeKeyBackup(waiting: 1);

      await logOut(tester, backup);

      expect(backup.waiting, isEmpty);
      expect(find.text('welcome'), findsOneWidget);
    });

    testWidgets('says nothing when the account has no backup', (tester) async {
      await logOut(tester, FakeKeyBackup(waiting: 1, enabled: false));

      expect(find.text('welcome'), findsOneWidget);
    });

    testWidgets('stays signed in while the user has not chosen', (
      tester,
    ) async {
      final l10n = await logOut(
        tester,
        FakeKeyBackup(waiting: 1, accepts: false),
      );

      expect(find.text('welcome'), findsNothing);
      expect(find.text(l10n.keyBackupFailedTitle), findsOneWidget);
    });

    testWidgets('a locked backup asks to unlock it, without a retry', (
      tester,
    ) async {
      final l10n = await logOut(
        tester,
        FakeKeyBackup(waiting: 1, unlocked: false),
      );

      expect(find.text(l10n.keyBackupLockedMessage), findsOneWidget);
      expect(find.text(l10n.keyBackupFailedMessage), findsNothing);
      expect(find.text(l10n.retry), findsNothing);

      await choose(tester, find.text(l10n.cancel));

      expect(find.text(l10n.keyBackupLockedMessage), findsNothing);
      expect(find.byType(Settings), findsOneWidget);
    });

    testWidgets('closing the dialog keeps the session', (tester) async {
      final l10n = await logOut(
        tester,
        FakeKeyBackup(waiting: 1, accepts: false),
      );

      await choose(
        tester,
        find.descendant(
          of: find.byType(ConfirmationDialogBuilder),
          matching: find.byType(IconButton),
        ),
      );

      expect(find.text(l10n.keyBackupFailedTitle), findsNothing);
      expect(find.byType(Settings), findsOneWidget);
    });

    testWidgets('a tap outside keeps the session', (tester) async {
      final l10n = await logOut(
        tester,
        FakeKeyBackup(waiting: 1, accepts: false),
      );

      await tester.tapAt(const Offset(5, 5));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text(l10n.keyBackupFailedTitle), findsNothing);
      expect(find.byType(Settings), findsOneWidget);
    });

    testWidgets('Sign out anyway signs out', (tester) async {
      final l10n = await logOut(
        tester,
        FakeKeyBackup(waiting: 1, accepts: false),
      );

      await choose(tester, find.text(l10n.signOutAnyway));

      expect(find.text('welcome'), findsOneWidget);
    });

    testWidgets('Sign out anyway leaves another account signed in', (
      tester,
    ) async {
      final flow = _LogoutFlow(tester);
      await flow.logOut(keyBackup: FakeKeyBackup(waiting: 1, accepts: false));

      flow.switchAccount();
      await choose(
        tester,
        find.text(lookupL10n(const Locale('en')).signOutAnyway),
      );

      expect(flow.failures, isEmpty);
      expect(find.byType(Settings), findsOneWidget);
      expect(find.text('welcome'), findsNothing);
    });

    testWidgets('an account switched while confirming is not backed up', (
      tester,
    ) async {
      final other = FakeKeyBackup(waiting: 1, accepts: false);

      await _LogoutFlow(tester).logOut(
        keyBackup: FakeKeyBackup(waiting: 1),
        switchToWhileConfirming: other,
      );

      expect(other.uploads, 0);
      expect(find.byType(Settings), findsOneWidget);
    });

    testWidgets('Retry signs out once the keys are saved', (tester) async {
      final backup = FakeKeyBackup(waiting: 1, accepts: false);
      final l10n = await logOut(tester, backup);

      await choose(tester, find.text(l10n.retry));
      expect(find.text(l10n.keyBackupFailedTitle), findsOneWidget);

      backup.accepts = true;
      await choose(tester, find.text(l10n.retry));
      expect(backup.waiting, isEmpty);
      expect(find.text('welcome'), findsOneWidget);
    });
  });

  group('logout from Settings during a call', () {
    testWidgets('leaves the call before the session is closed', (tester) async {
      final repository = FakeCallRepository();
      final flow = _LogoutFlow(tester);

      await flow.logOut(callRepository: repository);

      expect(
        repository.calls,
        containsAllInOrder(['disconnect', 'leave !room', 'client logout']),
      );
    });

    testWidgets('waits for a leave that is slow, not for one that never '
        'answers', (tester) async {
      final repository = FakeCallRepository();
      final flow = _LogoutFlow(tester);
      repository.leaveGate = Completer<void>();

      await flow.logOut(
        callRepository: repository,
        logoutFor: const Duration(seconds: 5),
      );
      expect(repository.calls, isNot(contains('client logout')));

      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
      expect(repository.calls, contains('client logout'));
      expect(find.text('welcome'), findsOneWidget);
    });

    testWidgets('logs out when the leave fails', (tester) async {
      final repository = FakeCallRepository()
        ..leaveError = const CallConnectionFailedException();
      final flow = _LogoutFlow(tester);

      await flow.logOut(callRepository: repository);

      expect(
        repository.calls,
        containsAllInOrder(['leave !room', 'client logout']),
      );
      expect(find.text('welcome'), findsOneWidget);
    });
  });
}

class _OnSecondLoadingDialog extends NavigatorObserver {
  _OnSecondLoadingDialog(this.onPush);

  final void Function() onPush;
  var _dialogs = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is DialogRoute && ++_dialogs == 2) onPush();
  }
}

class _FakeToMConfigurationsRepository extends Fake
    implements ToMConfigurationsRepository {
  _FakeToMConfigurationsRepository(
    this.stored, {
    this.readFails = false,
    this.readGate,
  });

  final Map<String, ToMConfigurations> stored;
  final bool readFails;
  final Completer<void>? readGate;

  @override
  Future<ToMConfigurations> getTomConfigurations(String userId) async {
    await readGate?.future;
    if (readFails) throw StateError('read failed');
    return stored[userId] ?? (throw ToMConfigurationNotFound());
  }
}
