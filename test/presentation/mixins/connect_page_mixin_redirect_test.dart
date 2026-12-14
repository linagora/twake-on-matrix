import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart'
    show FlutterWebAuth2Platform;
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/account/login_sessions.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/connect/sso_login_state.dart';
import 'package:twake_chat/presentation/mixins/connect_page_mixin.dart';
import 'package:twake_chat/providers/login_sessions_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../providers/fake_login_sessions.dart';

class _FakeClient extends Fake implements Client {
  @override
  Uri? homeserver = Uri.parse('https://matrix.example.com');

  @override
  String? userID = '@a:example.com';
}

/// The system browser: what the app asks for is kept, and the test plays the
/// homeserver (or whoever else reaches the loopback server first).
class _FakeWebAuth extends FlutterWebAuth2Platform {
  _FakeWebAuth(this.onAuthenticate);

  final Future<String> Function(Uri redirectUrl) onAuthenticate;
  final urls = <Uri>[];
  final callbackSchemes = <String>[];

  /// The redirect URL of the SSO URL of attempt [i].
  Uri redirectOf(int i) =>
      Uri.parse(urls[i].queryParameters['redirectUrl'] as String);

  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
    required Map<String, dynamic> options,
  }) {
    final uri = Uri.parse(url);
    urls.add(uri);
    callbackSchemes.add(callbackUrlScheme);
    return onAuthenticate(Uri.parse(uri.queryParameters['redirectUrl']!));
  }
}

class _Host with ConnectPageMixin {
  final loggedInWith = <String>[];

  @override
  Future<SsoLoginState> loginWithToken(
    LoginSessions sessions,
    Client client,
    String token, {
    String type = LoginType.mLoginToken,
  }) async {
    loggedInWith.add(token);
    return SsoLoginState.success;
  }
}

/// The wait on the loopback address only exists on Windows and Linux hosts:
/// flutter_web_auth_2 refuses its `http://127.0.0.1` scheme elsewhere.
final bool _needsLoopbackHost = !ConnectPageMixin.usesLoopbackRedirect;

void main() {
  group('ConnectPageMixin.loginRedirect', () {
    test('comes back to the app scheme on mobile and macOS', () {
      final redirect = ConnectPageMixin.loginRedirect(loopback: false);

      expect(redirect.redirectUrl, 'twake.chat://login');
      expect(redirect.callbackUrlScheme, 'twake.chat');
    });

    test('comes back to the loopback server on Windows and Linux', () {
      final redirect = ConnectPageMixin.loginRedirect(loopback: true);
      const port = ConnectPageMixin.loopbackRedirectPort;

      expect(redirect.redirectUrl, 'http://127.0.0.1:$port/login');
      // flutter_web_auth_2 binds its server to the port of this origin and
      // only takes an http URL on localhost or 127.0.0.1.
      final callback = Uri.parse(redirect.callbackUrlScheme);
      expect(callback.scheme, 'http');
      expect(callback.host, '127.0.0.1');
      expect(callback.port, port);
      expect(
        Uri.parse(redirect.redirectUrl).origin,
        redirect.callbackUrlScheme,
      );
    });
  });

  group('the loopback callback of the SSO login', () {
    late _Host host;
    late FlutterWebAuth2Platform previous;

    setUp(() {
      getIt.registerSingleton(ResponsiveUtils());
      host = _Host();
      previous = FlutterWebAuth2Platform.instance;
      TwakeApp.routerKey = GlobalKey<NavigatorState>();
    });

    tearDown(() async {
      FlutterWebAuth2Platform.instance = previous;
      await GetIt.I.reset();
    });

    Future<BuildContext> pumpApp(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            loginSessionsProvider.overrideWithValue(
              FakeLoginSessions(loginClient: () async => _FakeClient()),
            ),
          ],
          child: MaterialApp(
            navigatorKey: TwakeApp.routerKey,
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: const Scaffold(body: SizedBox()),
          ),
        ),
      );
      return tester.element(find.byType(Scaffold));
    }

    /// The homeserver keeps the query of the redirect URL and adds the token.
    String homeserverAnswer(Uri redirect) => redirect
        .replace(
          queryParameters: {...redirect.queryParameters, 'loginToken': 'good'},
        )
        .toString();

    testWidgets(
      'the callback that carries the state of this attempt logs in',
      skip: _needsLoopbackHost,
      (tester) async {
        FlutterWebAuth2Platform.instance = _FakeWebAuth(
          (redirect) async => homeserverAnswer(redirect),
        );
        final context = await pumpApp(tester);

        final result = await host.ssoLoginActionMobile(
          context: context,
          id: 'sso',
        );

        expect(result, SsoLoginState.success);
        expect(host.loggedInWith, ['good']);
      },
    );

    for (final (name, callback) in <(String, String)>[
      (
        'another state',
        'http://127.0.0.1:${ConnectPageMixin.loopbackRedirectPort}/login'
            '?state=guessed&loginToken=evil',
      ),
      (
        'an empty state',
        'http://127.0.0.1:${ConnectPageMixin.loopbackRedirectPort}/login'
            '?state=&loginToken=evil',
      ),
      (
        'no state',
        'http://127.0.0.1:${ConnectPageMixin.loopbackRedirectPort}/login'
            '?loginToken=evil',
      ),
    ]) {
      testWidgets(
        'a callback with $name is refused: the user is told and nobody logs in',
        skip: _needsLoopbackHost,
        (tester) async {
          FlutterWebAuth2Platform.instance = _FakeWebAuth(
            (_) async => callback,
          );
          final context = await pumpApp(tester);

          final result = await host.ssoLoginActionMobile(
            context: context,
            id: 'sso',
          );
          await tester.pump();

          expect(result, isNot(SsoLoginState.success));
          expect(host.loggedInWith, isEmpty);
          expect(find.byType(SnackBar), findsOneWidget);
        },
      );
    }

    testWidgets(
      'two attempts wait with two different states',
      skip: _needsLoopbackHost,
      (tester) async {
        final platform = _FakeWebAuth(
          (redirect) async => homeserverAnswer(redirect),
        );
        FlutterWebAuth2Platform.instance = platform;
        final context = await pumpApp(tester);

        await host.ssoLoginActionMobile(context: context, id: 'sso');
        await host.ssoLoginActionMobile(context: context, id: 'sso');

        final states = [
          for (var i = 0; i < 2; i++)
            platform.redirectOf(i).queryParameters['state'],
        ];
        expect(states, everyElement(isNotEmpty));
        expect(states[0], isNot(states[1]));
      },
    );

    testWidgets(
      'on mobile and macOS the redirect is exactly twake.chat://login',
      (tester) async {
        // Whatever the host: Linux and Windows would take the loopback.
        ConnectPageMixin.debugUsesLoopbackRedirect = false;
        addTearDown(() => ConnectPageMixin.debugUsesLoopbackRedirect = null);
        final platform = _FakeWebAuth(
          (redirect) async => '$redirect?loginToken=good',
        );
        FlutterWebAuth2Platform.instance = platform;
        final context = await pumpApp(tester);

        final result = await host.ssoLoginActionMobile(
          context: context,
          id: 'sso',
        );

        expect(result, SsoLoginState.success);
        expect(platform.redirectOf(0).toString(), 'twake.chat://login');
        expect(platform.callbackSchemes, ['twake.chat']);
        expect(host.loggedInWith, ['good']);
      },
    );
  });
}
