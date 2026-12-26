import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart'
    show FlutterWebAuth2Platform;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/presentation/mixins/connect_page_mixin.dart';
import 'package:twake_chat/providers/login_sessions_provider.dart';

import '../../providers/fake_login_sessions.dart';

const _homeserver = 'https://matrix.example.com';
const _loopbackOrigin =
    'http://127.0.0.1:${ConnectPageMixin.loopbackRedirectPort}';

class _FakeClient extends Fake implements Client {
  @override
  Uri? homeserver = Uri.parse(_homeserver);
}

class _Browser extends FlutterWebAuth2Platform {
  late final Completer<String> wait;
  late String url;
  late String callbackUrlScheme;
  late Map<String, dynamic> options;
  var cancels = 0;

  String get redirectUrl => Uri.parse(url).queryParameters['redirectUrl']!;

  String get callback => '$redirectUrl&loginToken=good';

  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
    required Map<String, dynamic> options,
  }) {
    this.url = url;
    this.callbackUrlScheme = callbackUrlScheme;
    this.options = options;
    wait = Completer<String>();
    return wait.future;
  }

  @override
  Future<void> clearAllDanglingCalls() async {
    cancels++;
    if (wait.isCompleted) return;
    wait.completeError(PlatformException(code: 'CANCELED'));
  }
}

class _Host with ConnectPageMixin {}

class _Login {
  final browserWait = <bool>[];
  String? result;
  Object? error;

  void follow(Future<String> login) {
    login.then<void>(
      (url) => result = url,
      onError: (Object e) {
        error = e;
      },
    );
  }
}

late _Browser _browser;
late FlutterWebAuth2Platform _previous;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump();
  }
}

Future<void> _leaveAndComeBack(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  await tester.pump();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await _settle(tester);
}

Future<_Login> _startFromScreen(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        loginSessionsProvider.overrideWithValue(
          FakeLoginSessions(loginClient: () async => _FakeClient()),
        ),
      ],
      child: const MaterialApp(home: SizedBox()),
    ),
  );
  final login = _Login();
  login.follow(
    _Host().authenticateWithWebAuth(
      context: tester.element(find.byType(SizedBox)),
      id: 'sso',
      onBrowserWait: login.browserWait.add,
    ),
  );
  await _settle(tester);
  return login;
}

Future<_Login> _startDirectly(WidgetTester tester) async {
  final login = _Login()
    ..follow(
      ConnectPageMixin.webAuthenticate(homeserver: _homeserver, id: 'sso'),
    );
  await _settle(tester);
  return login;
}

String _expectedUrl(String redirectUrl) =>
    '$_homeserver/_matrix/client/r0/login/sso/redirect/sso'
    '?redirectUrl=${Uri.encodeQueryComponent(redirectUrl)}';

Map<String, dynamic> _expectedOptions({required bool useWebview}) =>
    FlutterWebAuth2Options(
      intentFlags: ephemeralIntentFlags,
      windowName: '_self',
      useWebview: useWebview,
    ).toJson();

void main() {
  setUp(() {
    _previous = FlutterWebAuth2Platform.instance;
    _browser = _Browser();
    FlutterWebAuth2Platform.instance = _browser;
  });

  tearDown(() {
    ConnectPageMixin.debugUsesLoopbackRedirect = null;
    FlutterWebAuth2Platform.instance = _previous;
  });

  group('with the loopback redirect', _loopbackTests);
  group('without the loopback redirect', _appSchemeTests);
}

void _loopbackTests() {
  setUp(() => ConnectPageMixin.debugUsesLoopbackRedirect = true);

  for (final (entry, start) in [
    ('the login screen', _startFromScreen),
    ('webAuthenticate', _startDirectly),
  ]) {
    testWidgets('from $entry, coming back to the app does not cancel the '
        'pending login', (tester) async {
      final login = await start(tester);
      expect(login.error, isNull);

      await _leaveAndComeBack(tester);

      expect(_browser.cancels, 0);
      expect(login.error, isNull);

      _browser.wait.complete(_browser.callback);
      await _settle(tester);

      expect(login.result, _browser.callback);
    });
  }

  testWidgets('after coming back to the app, Cancel still ends the login', (
    tester,
  ) async {
    final login = await _startFromScreen(tester);
    await _leaveAndComeBack(tester);
    expect(login.browserWait, [true]);
    expect(login.error, isNull);

    await ConnectPageMixin.cancelWebAuthenticate();
    await _settle(tester);

    expect(
      login.error,
      isA<PlatformException>().having((e) => e.code, 'code', 'CANCELED'),
    );
    expect(login.browserWait, [true, false]);
  });

  testWidgets('the platform gets the SSO url, the loopback origin and the '
      'system browser options', (tester) async {
    final login = await _startFromScreen(tester);
    expect(login.error, isNull);

    final redirect = Uri.parse(_browser.redirectUrl);
    expect(redirect.toString(), startsWith('$_loopbackOrigin/login?state='));
    expect(redirect.queryParameters['state'], isNotEmpty);
    expect(_browser.url, _expectedUrl(_browser.redirectUrl));
    expect(_browser.callbackUrlScheme, _loopbackOrigin);
    expect(_browser.options, _expectedOptions(useWebview: false));
  });
}

void _appSchemeTests() {
  setUp(() => ConnectPageMixin.debugUsesLoopbackRedirect = false);

  testWidgets('coming back to the app without an answer still cancels the '
      'login', (tester) async {
    final login = await _startFromScreen(tester);

    await _leaveAndComeBack(tester);

    expect(_browser.cancels, 1);
    expect(
      login.error,
      isA<PlatformException>().having((e) => e.code, 'code', 'CANCELED'),
    );
    expect(login.browserWait, isEmpty);
  });

  testWidgets('the platform gets the same url, scheme and options', (
    tester,
  ) async {
    await _startFromScreen(tester);

    expect(_browser.redirectUrl, 'twake.chat://login');
    expect(_browser.url, _expectedUrl('twake.chat://login'));
    expect(_browser.callbackUrlScheme, 'twake.chat');
    expect(_browser.options, _expectedOptions(useWebview: true));

    await _leaveAndComeBack(tester);
  });
}
