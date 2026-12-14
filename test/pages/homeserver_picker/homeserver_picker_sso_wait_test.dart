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
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_constants.dart';
import 'package:twake_chat/data/drive/datasources_impl/twake_sso_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/sources/twake_sso_source.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/homeserver_picker/homeserver_picker.dart';
import 'package:twake_chat/presentation/mixins/connect_page_mixin.dart';
import 'package:twake_chat/presentation/model/client_login_state_event.dart';
import 'package:twake_chat/providers/login_sessions_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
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

/// The summary the check of the homeserver finds. [withDrive] adds what lets
/// the login sign in once, with the Drive of the homeserver.
HomeserverSummary _summary({required bool withDrive}) => HomeserverSummary(
  discoveryInformation: DiscoveryInformation.fromJson({
    'm.homeserver': {'base_url': 'https://matrix.example.com/'},
    if (withDrive) ...{
      'm.authentication': {'issuer': 'https://sso.example'},
      'app.twake.chat': {'enable_twake_drive': true},
    },
  }),
  versions: GetVersionsResponse(versions: const ['v1.11']),
  loginFlows: [
    LoginFlow.fromJson(_loginTypes['flows'][0]),
    if (withDrive) LoginFlow(type: AppConstants.jwtLoginType),
  ],
);

class _Sessions extends FakeLoginSessions {
  _Sessions(Future<Client> Function() loginClient, this.summary)
    : super(loginClient: loginClient);

  final HomeserverSummary summary;

  /// The login with the token runs until the test lets it end.
  final loginRuns = Completer<void>();
  var loginStarted = false;
  var checks = 0;

  @override
  Future<HomeserverSummary> checkHomeserver(
    Client client,
    Uri homeserver, {
    Duration? timeout,
  }) async {
    checks++;
    return homeserverSummary = summary;
  }

  @override
  Future<T> trackLogin<T>(
    Client client,
    Future<T> Function() login, {
    required String loginType,
  }) async {
    loginStarted = true;
    await loginRuns.future;
    throw StateError('the test ended the login');
  }
}

/// What the progress dialog of the token login listens to.
class _FakeMatrixState extends Fake implements MatrixState {
  @override
  final onClientLoginStateChanged =
      StreamController<ClientLoginStateEvent>.broadcast();

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

/// The sign-in with the Drive SSO: it does not use the system browser.
class _DriveSso implements TwakeSsoSource {
  final signInResult = Completer<DriveIdToken>();
  var asked = false;

  @override
  Future<DriveIdToken> signIn() {
    asked = true;
    return signInResult.future;
  }

  @override
  Future<DriveIdToken> refresh(String refreshToken) =>
      throw StateError('no refresh in a login');
}

/// The system browser: the login waits until the test answers or the user
/// cancels.
class _FakeBrowser extends FlutterWebAuth2Platform {
  final waits = <Completer<String>>[];
  final urls = <String>[];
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
    urls.add(url);
    if (throwOnOpen != null) return Future.error(throwOnOpen!);
    final wait = Completer<String>();
    waits.add(wait);
    return wait.future;
  }

  /// The browser comes back to the app with a login token, as the
  /// homeserver sends it to the redirect URL of the login.
  void comeBack({int wait = 0}) {
    final redirect = Uri.parse(
      Uri.parse(urls[wait]).queryParameters['redirectUrl']!,
    );
    waits[wait].complete(
      redirect
          .replace(
            queryParameters: {...redirect.queryParameters, 'loginToken': 'abc'},
          )
          .toString(),
    );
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

late _FakeBrowser _browser;
late FlutterWebAuth2Platform previous;
late Completer<Client> clientRequest;
late _Sessions _sessions;
late _DriveSso _driveSso;
late L10n l10n;

Future<void> pumpPicker(WidgetTester tester, {bool withDrive = false}) async {
  final summary = _summary(withDrive: withDrive);
  _sessions = _Sessions(() => clientRequest.future, summary);
  _driveSso = _DriveSso();
  await tester.binding.setSurfaceSize(const Size(400, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        loginSessionsProvider.overrideWithValue(_sessions),
        twakeSsoSourceProvider(
          summary.twakeDriveConfig,
        ).overrideWithValue(_driveSso),
      ],
      child: MaterialApp(
        navigatorKey: TwakeApp.routerKey,
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: L10n.localizationsDelegates,
        builder: (context, child) => Provider<MatrixState>.value(
          value: _FakeMatrixState(),
          child: child,
        ),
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

/// Pumps until [done], letting real time pass for the real storage.
Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  await tester.pump();
}

/// Taps the login button, then lets the check of the homeserver (real
/// storage) run until the login reaches the system browser.
Future<void> startLogin(WidgetTester tester) async {
  final waitsBefore = _browser.waits.length;
  final attemptsBefore = _browser.attempts;
  await tester.tap(loginButton());
  await pumpUntil(
    tester,
    () =>
        _browser.waits.length > waitsBefore ||
        _browser.attempts > attemptsBefore,
  );
  await tester.pump();
}

Finder progressBar() => find.descendant(
  of: loginButton(),
  matching: find.byType(LinearProgressIndicator),
);

void _waitForTheBrowserTests() {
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

      expect(_browser.waits, hasLength(1));
      expect(buttonSaying(l10n.cancel), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );
}

void _afterTheBrowserTests() {
  testWidgets('once the browser came back, the login that goes on shows the '
      'progress bar, not Cancel', (tester) async {
    await pumpPicker(tester);
    await startLogin(tester);

    _browser.comeBack();
    await pumpUntil(tester, () => _sessions.loginStarted);

    expect(_sessions.loginStarted, isTrue, reason: 'the token login runs');
    expect(buttonSaying(l10n.cancel), findsNothing);
    expect(progressBar(), findsOneWidget);
    expect(_browser.cancels, 0);
  });

  testWidgets('a login that signs in once with the Drive SSO never offers '
      'Cancel: no browser is waited for', (tester) async {
    await pumpPicker(tester, withDrive: true);

    await tester.tap(loginButton());
    await pumpUntil(tester, () => _driveSso.asked);

    expect(_browser.attempts, 0, reason: 'the Drive SSO does not use it');
    expect(buttonSaying(l10n.cancel), findsNothing);
    expect(progressBar(), findsOneWidget);

    _driveSso.signInResult.complete(
      DriveIdToken(
        value: 'sso-id-token',
        expiresAt: DateTime.utc(2030),
        workplaceFqdn: 'alice.twake.example',
      ),
    );
    await pumpUntil(tester, () => _sessions.loginStarted);

    expect(_sessions.loginStarted, isTrue, reason: 'the token login runs');
    expect(buttonSaying(l10n.cancel), findsNothing);
    expect(progressBar(), findsOneWidget);
  });
}

void _cancelTests() {
  testWidgets(
    'cancelling ends the wait without an error and the user can try again',
    skip: _noBrowserWait,
    (tester) async {
      await pumpPicker(tester);
      await startLogin(tester);

      await tester.tap(buttonSaying(l10n.cancel));
      await tester.pump();
      await tester.pump();

      expect(_browser.cancels, 1);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text(l10n.oopsSomethingWentWrong), findsNothing);
      expect(buttonSaying(l10n.cancel), findsNothing);
      expect(buttonSaying(l10n.continueProcess), findsOneWidget);

      await startLogin(tester);

      expect(_browser.waits, hasLength(2), reason: 'the login started again');
      expect(buttonSaying(l10n.cancel), findsOneWidget);
    },
  );

  testWidgets(
    'a login that fails with an error does not leave the button on Cancel',
    skip: _noBrowserWait,
    (tester) async {
      _browser.throwOnOpen = StateError('no way to open the browser');
      await pumpPicker(tester);
      await startLogin(tester);

      expect(buttonSaying(l10n.cancel), findsNothing);
      expect(buttonSaying(l10n.continueProcess), findsOneWidget);

      // The button logs in again instead of cancelling a wait that is over.
      _browser.throwOnOpen = null;
      await startLogin(tester);

      expect(_browser.cancels, 0);
      expect(_browser.waits, hasLength(1));
    },
  );
}

/// The button and the text field both submit again while a check runs.
void _submittedAgainTests() {
  Future<void> submitTwiceThenLetTheClientCome(WidgetTester tester) async {
    await tester.tap(loginButton());
    await tester.pump();
    await tester.tap(loginButton());
    await tester.pump();
    await tester.tap(find.byType(TextField));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    clientRequest.complete(_FakeClient());
    await pumpUntil(tester, () => _browser.attempts > 0);
    await tester.pump();
  }

  testWidgets('a second submission while the first one loads does nothing: '
      'one check of the homeserver, one browser authentication', (
    tester,
  ) async {
    clientRequest = Completer<Client>();
    await pumpPicker(tester);

    await submitTwiceThenLetTheClientCome(tester);

    expect(_sessions.checks, 1);
    expect(_browser.attempts, 1);
  });

  testWidgets('the end of the first run does not clear the Cancel of a '
      'second one: the user can submit again once the first failed', (
    tester,
  ) async {
    _browser.throwOnOpen = StateError('no way to open the browser');
    await pumpPicker(tester);
    await startLogin(tester);
    expect(_sessions.checks, 1);

    _browser.throwOnOpen = null;
    await startLogin(tester);

    expect(_sessions.checks, 2);
    expect(_browser.waits, hasLength(1));
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    getIt.registerSingleton(ResponsiveUtils());
    _browser = _FakeBrowser();
    previous = FlutterWebAuth2Platform.instance;
    FlutterWebAuth2Platform.instance = _browser;
    clientRequest = Completer<Client>()..complete(_FakeClient());
    TwakeApp.routerKey = GlobalKey<NavigatorState>();
  });

  tearDown(() async {
    FlutterWebAuth2Platform.instance = previous;
    await GetIt.I.reset();
  });

  _waitForTheBrowserTests();
  _afterTheBrowserTests();
  _cancelTests();
  _submittedAgainTests();
}
