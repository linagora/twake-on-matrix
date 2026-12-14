import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart'
    show FlutterWebAuth2Platform;
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/homeserver_picker/homeserver_picker.dart';
import 'package:twake_chat/presentation/mixins/connect_page_mixin.dart';
import 'package:twake_chat/providers/login_sessions_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../providers/fake_login_sessions.dart';

/// A homeserver that offers one identity provider and no registration.
class _FakeClient extends Fake implements Client {
  @override
  Uri? homeserver = Uri.parse('https://matrix.example.com');

  @override
  Future<RegisterResponse> register({
    String? deviceId,
    String? initialDeviceDisplayName,
    bool? refreshToken,
    String? password,
    String? username,
    AuthenticationData? auth,
    bool? inhibitLogin,
    AccountKind? kind,
    void Function(InitState)? onInitStateChanged,
  }) async => throw MatrixException.fromJson({
    'errcode': 'M_FORBIDDEN',
    'error': 'Registration is disabled',
  });

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #request) {
      return super.noSuchMethod(invocation);
    }
    return Future<Map<String, dynamic>>.value(_loginTypes);
  }
}

final _loginTypes = <String, dynamic>{
  'flows': [
    {
      'type': 'm.login.sso',
      'identity_providers': [
        {'id': 'idp', 'name': 'IdP'},
      ],
    },
  ],
};

class _Sessions extends FakeLoginSessions {
  _Sessions(Future<Client> Function() loginClient)
    : super(loginClient: loginClient);

  @override
  Future<HomeserverSummary> checkHomeserver(
    Client client,
    Uri homeserver, {
    Duration? timeout,
  }) async => homeserverSummary = HomeserverSummary(
    discoveryInformation: DiscoveryInformation.fromJson({
      'm.homeserver': {'base_url': 'https://matrix.example.com/'},
    }),
    versions: GetVersionsResponse(versions: const ['v1.11']),
    loginFlows: [LoginFlow.fromJson(_loginTypes['flows'][0])],
  );
}

/// The system browser: the login waits until the test answers or the user
/// cancels.
class _FakeBrowser extends FlutterWebAuth2Platform {
  final waits = <Completer<String>>[];
  int cancels = 0;
  int attempts = 0;
  Object? throwOnOpen;

  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
    required Map<String, dynamic> options,
  }) {
    attempts++;
    if (throwOnOpen != null) return Future.error(throwOnOpen!);
    final wait = Completer<String>();
    waits.add(wait);
    return wait.future;
  }

  /// What the plugin does: every waiting call fails with `CANCELED`.
  @override
  Future<void> clearAllDanglingCalls() async {
    cancels++;
    for (final wait in waits.where((w) => !w.isCompleted)) {
      wait.completeError(PlatformException(code: 'CANCELED'));
    }
  }
}

/// Cancelling the wait for the browser only exists on Windows and Linux.
final bool _noBrowserWait = !ConnectPageMixin.usesLoopbackRedirect;

void main() {
  late _FakeBrowser browser;
  late FlutterWebAuth2Platform previous;
  late Completer<Client> clientRequest;
  late L10n l10n;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    getIt.registerSingleton(ResponsiveUtils());
    browser = _FakeBrowser();
    previous = FlutterWebAuth2Platform.instance;
    FlutterWebAuth2Platform.instance = browser;
    clientRequest = Completer<Client>()..complete(_FakeClient());
    TwakeApp.routerKey = GlobalKey<NavigatorState>();
  });

  tearDown(() async {
    FlutterWebAuth2Platform.instance = previous;
    await GetIt.I.reset();
  });

  Future<void> pumpPicker(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          loginSessionsProvider.overrideWithValue(
            _Sessions(() => clientRequest.future),
          ),
        ],
        child: MaterialApp(
          navigatorKey: TwakeApp.routerKey,
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: L10n.localizationsDelegates,
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: const HomeserverPicker(
            arg: HomeserverPickerArg(type: HomeserverPickerType.singleAccount),
          ),
        ),
      ),
    );
    await tester.pump();
    l10n = L10n.of(tester.element(find.byType(HomeserverPicker)))!;
  }

  Finder loginButton() => find.byType(ElevatedButton);

  Finder buttonSaying(String text) =>
      find.descendant(of: loginButton(), matching: find.text(text));

  /// Taps the login button, then lets the check of the homeserver (real
  /// storage) run until the login reaches the system browser.
  Future<void> startLogin(WidgetTester tester) async {
    final waitsBefore = browser.waits.length;
    final attemptsBefore = browser.attempts;
    await tester.tap(loginButton());
    for (var i = 0; i < 200; i++) {
      await tester.pump();
      if (browser.waits.length > waitsBefore ||
          browser.attempts > attemptsBefore) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pump();
    await tester.pump();
  }

  testWidgets('while the homeserver is being checked the button shows the '
      'progress bar, not Cancel', (tester) async {
    clientRequest = Completer<Client>();
    await pumpPicker(tester);

    await tester.tap(loginButton());
    await tester.pump();

    expect(
      find.descendant(
        of: loginButton(),
        matching: find.byType(LinearProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(buttonSaying(l10n.cancel), findsNothing);
  });

  testWidgets(
    'while the login waits for the system browser the button offers Cancel',
    skip: _noBrowserWait,
    (tester) async {
      await pumpPicker(tester);

      await startLogin(tester);

      expect(browser.waits, hasLength(1));
      expect(buttonSaying(l10n.cancel), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'cancelling ends the wait without an error and the user can try again',
    skip: _noBrowserWait,
    (tester) async {
      await pumpPicker(tester);
      await startLogin(tester);

      await tester.tap(buttonSaying(l10n.cancel));
      await tester.pump();
      await tester.pump();

      expect(browser.cancels, 1);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text(l10n.oopsSomethingWentWrong), findsNothing);
      expect(buttonSaying(l10n.cancel), findsNothing);
      expect(buttonSaying(l10n.continueProcess), findsOneWidget);

      await startLogin(tester);

      expect(browser.waits, hasLength(2), reason: 'the login started again');
      expect(buttonSaying(l10n.cancel), findsOneWidget);
    },
  );

  testWidgets(
    'a login that fails with an error does not leave the button on Cancel',
    skip: _noBrowserWait,
    (tester) async {
      browser.throwOnOpen = StateError('no way to open the browser');
      await pumpPicker(tester);
      await startLogin(tester);

      expect(buttonSaying(l10n.cancel), findsNothing);
      expect(buttonSaying(l10n.continueProcess), findsOneWidget);

      // The button logs in again instead of cancelling a wait that is over.
      browser.throwOnOpen = null;
      await startLogin(tester);

      expect(browser.cancels, 0);
      expect(browser.waits, hasLength(1));
    },
  );
}
