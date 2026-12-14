import 'dart:math';

import 'package:twake_chat/data/drive/datasources_impl/sso_refresh_token_store.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/twake_sso_source.provider.dart';
import 'package:twake_chat/data/drive/sources/pkce_generator.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/utils/login_failed_snackbar.dart';
import 'package:twake_chat/data/account/login_sessions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:twake_chat/providers/login_sessions_provider.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/app_constants.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/providers/sso_token_vault_provider.dart';
import 'package:twake_chat/pages/connect/connect_page.dart';
import 'package:twake_chat/pages/connect/sso_login_state.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/presentation/model/client_login_state_event.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart'
    show FlutterWebAuth2Platform;

import 'package:matrix/matrix.dart';

typedef OnSAASRegistrationTimeoutCallback = void Function();
typedef OnSAASRegistrationErrorCallback = void Function(Object?);

mixin ConnectPageMixin {
  static const saasRegistrationTimeout = Duration(seconds: 120);

  static const windowNameValue = '_self';

  LoginSessions _sessionsOf(BuildContext context) => ProviderScope.containerOf(
    context,
    listen: false,
  ).read(loginSessionsProvider);

  bool supportsFlow({
    required BuildContext context,
    required String flowType,
  }) =>
      _sessionsOf(
        context,
      ).homeserverSummary?.loginFlows.any((flow) => flow.type == flowType) ??
      false;

  bool supportsSso(BuildContext context) =>
      supportsFlow(context: context, flowType: 'm.login.sso');

  bool supportsLogin(BuildContext context) =>
      supportsFlow(context: context, flowType: 'm.login.password');

  bool get homeserverIsConfigured =>
      AppConfig.homeserver != AppConfig.sampleValue ||
      AppConfig.homeserver.isNotEmpty;

  /// The port the SSO login comes back to on Windows and Linux.
  @visibleForTesting
  static const loopbackRedirectPort = 29173;

  /// On Windows and Linux the login runs in the system browser and comes back
  /// to a server of the app on the loopback address (RFC 8252). The webview of
  /// `flutter_web_auth_2` waits for the `twake.chat://` redirect, which
  /// WebView2 does not hand back: the window stayed open on the homeserver
  /// callback, and loading that page again failed with `missing_session`.
  static bool get usesLoopbackRedirect =>
      debugUsesLoopbackRedirect ??
      (PlatformInfos.isWindows || PlatformInfos.isLinux);

  /// Lets a spec choose the redirect, whatever the host it runs on.
  @visibleForTesting
  static bool? debugUsesLoopbackRedirect;

  static String _getRedirectUrlScheme(String redirectUrl) {
    return Uri.parse(redirectUrl).scheme;
  }

  /// The URL the homeserver sends the `loginToken` to, and what
  /// `flutter_web_auth_2` waits for: its scheme, or the loopback origin.
  ///
  /// The loopback server answers the first request it gets, whoever sends it:
  /// [state] ties the callback to this attempt (RFC 8252, section 8.9). The
  /// homeserver keeps the query of the redirect URL and adds `loginToken`.
  @visibleForTesting
  static ({String redirectUrl, String callbackUrlScheme}) loginRedirect({
    required bool loopback,
    String? state,
  }) {
    if (loopback) {
      const origin = 'http://127.0.0.1:$loopbackRedirectPort';
      return (
        redirectUrl: state == null
            ? '$origin/login'
            : '$origin/login?state=${Uri.encodeQueryComponent(state)}',
        callbackUrlScheme: origin,
      );
    }
    final redirectUrl = '${AppConfig.appOpenUrlScheme.toLowerCase()}://login';
    return (
      redirectUrl: redirectUrl,
      callbackUrlScheme: _getRedirectUrlScheme(redirectUrl),
    );
  }

  /// Whether [callbackUrl] carries the [state] of this attempt.
  @visibleForTesting
  static bool callbackHasState(String callbackUrl, String state) =>
      Uri.parse(callbackUrl).queryParameters['state'] == state;

  /// Stops the wait for the system browser: `webAuthenticate` then fails with
  /// a `CANCELED` [PlatformException], which is not an error.
  static Future<void> cancelWebAuthenticate() =>
      FlutterWebAuth2Platform.instance.clearAllDanglingCalls();

  static String _getAuthenticateUrl({
    required String homeserver,
    required String id,
    required String redirectUrl,
  }) {
    final normalizedHomeserver = homeserver.replaceFirst(RegExp(r'/*$'), '');
    final ssoRedirectUri =
        '$normalizedHomeserver/_matrix/client/r0/login/sso/redirect/${Uri.encodeComponent(id)}';
    final redirectUrlEncode = Uri.encodeQueryComponent(redirectUrl);
    return '$ssoRedirectUri?redirectUrl=$redirectUrlEncode';
  }

  Future<String> authenticateWithWebAuth({
    required BuildContext context,
    required String id,
    ValueChanged<bool>? onBrowserWait,
  }) async {
    // Read before the await: `loginClient` waits for the cleanup retries and
    // the screen may be gone by then.
    final container = ProviderScope.containerOf(context, listen: false);
    final client = await container.read(loginSessionsProvider).loginClient();
    final homeserver = client.homeserver?.toString() ?? '';
    if (homeserver.isEmpty) {
      throw StateError('Homeserver is not configured for SSO');
    }
    if (!usesLoopbackRedirect) {
      return webAuthenticate(homeserver: homeserver, id: id);
    }
    // Only now: before it, there is no browser login to cancel.
    onBrowserWait?.call(true);
    try {
      return await webAuthenticate(homeserver: homeserver, id: id);
    } finally {
      onBrowserWait?.call(false);
    }
  }

  /// Runs the SSO flow of [homeserver] with the identity provider [id] and
  /// returns the callback URL, which carries the `loginToken`.
  static Future<String> webAuthenticate({
    required String homeserver,
    required String id,
  }) async {
    final loopback = usesLoopbackRedirect;
    final state = PkceGenerator(Random.secure()).randomToken();
    final redirect = loginRedirect(loopback: loopback, state: state);
    final url = _getAuthenticateUrl(
      homeserver: homeserver,
      id: id,
      redirectUrl: redirect.redirectUrl,
    );
    final result = await FlutterWebAuth2.authenticate(
      url: url,
      callbackUrlScheme: redirect.callbackUrlScheme,
      options: FlutterWebAuth2Options(
        intentFlags: ephemeralIntentFlags,
        windowName: windowNameValue,
        useWebview: !loopback,
      ),
    );
    if (loopback && !callbackHasState(result, state)) {
      // Not logged with its text: the callback of the browser is in it.
      throw const FormatException(
        'SSO callback without the state of this login',
      );
    }
    return result;
  }

  Future<SsoLoginState> ssoLoginAction({
    required BuildContext context,
    required String id,
    ValueChanged<bool>? onBrowserWait,
  }) async {
    return ssoLoginActionMobile(
      context: context,
      id: id,
      onBrowserWait: onBrowserWait,
    );
  }

  /// [onBrowserWait] hears true while the system browser is awaited, the only
  /// time [cancelWebAuthenticate] can stop the login.
  Future<SsoLoginState> ssoLoginActionMobile({
    required BuildContext context,
    required String id,
    ValueChanged<bool>? onBrowserWait,
  }) async {
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      // The Drive of the homeserver being signed in to, not the active
      // account's: this login may add another account.
      final config = _loginSummaryOf(context).twakeDriveConfig;
      final signsInOnce = _signsInOnce(context, config);
      final issuer = config.ssoUrl;
      final DriveIdToken? tokens;
      final String token;
      if (signsInOnce) {
        tokens = await container.read(twakeSsoSourceProvider(config)).signIn();
        token = tokens.value;
      } else {
        tokens = null;
        final result = await authenticateWithWebAuth(
          context: context,
          id: id,
          onBrowserWait: onBrowserWait,
        );
        if (!context.mounted) return SsoLoginState.error;
        final loginToken = Uri.parse(result).queryParameters['loginToken'];
        if (loginToken == null || loginToken.isEmpty) {
          showLoginFailedSnackBar(null);
          return SsoLoginState.tokenEmpty;
        }
        token = loginToken;
      }
      if (!context.mounted) return SsoLoginState.error;
      final sessions = _sessionsOf(context);
      final client = await sessions.loginClient();
      // `loginClient` waits for the cleanup retries: the user may have left.
      if (!context.mounted) return SsoLoginState.error;
      final state = await loginWithToken(
        sessions,
        client,
        token,
        type: signsInOnce ? AppConstants.jwtLoginType : LoginType.mLoginToken,
      );
      final userId = client.userID;
      if (tokens != null && state == SsoLoginState.success && userId != null) {
        // Drive finds them when the account is active: the login runs first.
        container.read(ssoTokenVaultProvider).put(userId, tokens);
        await _rememberRefreshToken(
          container,
          userId,
          tokens.refreshToken,
          issuer: issuer,
        );
      }
      return state;
    } on DriveSignInCancelled {
      Logs().i('ConnectPageMixin:: ssoLoginActionMobile(): cancelled');
      return SsoLoginState.error;
    } on DriveException catch (e) {
      // The SSO source has logged the failure, with its reason.
      showLoginFailedSnackBar(e);
      return SsoLoginState.error;
    } on PlatformException catch (e) {
      // Only a cancel of the web auth stays silent, and it is not an error.
      if (e.code == 'CANCELED') {
        Logs().i('ConnectPageMixin:: ssoLoginActionMobile(): cancelled');
        return SsoLoginState.error;
      }
      Logs().e('ConnectPageMixin:: ssoLoginActionMobile(): error: $e');
      showLoginFailedSnackBar(e);
      return SsoLoginState.error;
    } on Exception catch (e) {
      // Not logged with its text: the callback of the browser is in it.
      Logs().e('ConnectPageMixin:: ssoLoginActionMobile(): error');
      showLoginFailedSnackBar(e);
      return SsoLoginState.error;
    }
  }

  /// Keeps the refresh token for the next start. A store that fails does not
  /// fail the login: the next start signs in again for Drive.
  Future<void> _rememberRefreshToken(
    ProviderContainer container,
    String userId,
    String? refreshToken, {
    required String issuer,
  }) async {
    if (refreshToken == null) return;
    try {
      await container
          .read(ssoRefreshTokenStoreProvider)
          .write(userId, refreshToken, issuer: issuer);
    } on Exception {
      Logs().w('ConnectPageMixin:: could not keep the SSO refresh token');
    }
  }

  /// One sign-in at the SSO opens both the Matrix session and Drive, when the
  /// SSO is configured, the homeserver takes its id token and it offers no
  /// choice of identity provider. Otherwise the login goes through the
  /// homeserver SSO as before, with the provider the user chose.
  bool _signsInOnce(BuildContext context, DriveConfig config) {
    return config.isEnabled &&
        supportsFlow(context: context, flowType: AppConstants.jwtLoginType) &&
        _identityProviderCount(context) <= 1;
  }

  HomeserverSummary? _loginSummaryOf(BuildContext context) =>
      _sessionsOf(context).homeserverSummary;

  int _identityProviderCount(BuildContext context) {
    final flows = _loginSummaryOf(context)?.loginFlows;
    for (final flow in flows ?? const <LoginFlow>[]) {
      if (flow.type != AuthenticationTypes.sso) continue;
      final providers = flow.additionalProperties['identity_providers'];
      return providers is List ? providers.length : 0;
    }
    return 0;
  }

  Future<void> tryLogoutSso(String? url) async {
    if (url == null) return;
    final urlScheme = _getRedirectUrlScheme(_generatePostLogoutRedirectUrl());
    try {
      final result = await FlutterWebAuth2.authenticate(
        url: url,
        callbackUrlScheme: urlScheme,
        options: const FlutterWebAuth2Options(windowName: windowNameValue),
      );
      Logs().d('tryLogoutSso::result: $result');
    } catch (e) {
      Logs().d('tryLogoutSso::error: $e');
      rethrow;
    }
  }

  String _generatePostLogoutRedirectUrl() {
    return '${AppConfig.appOpenUrlScheme.toLowerCase()}://redirect';
  }

  List<IdentityProvider>? identityProviders({
    Map<String, dynamic>? rawLoginTypes,
  }) {
    final loginTypes = rawLoginTypes;
    if (loginTypes == null) return null;

    final flows = loginTypes.tryGetList('flows');
    if (flows == null) return null;

    try {
      final ssoFlow = flows.singleWhere(
        (flow) => flow['type'] == AuthenticationTypes.sso,
      );

      final rawProviders = ssoFlow['identity_providers'];

      // If no identity_providers field, return a generic SSO provider
      if (rawProviders == null) {
        return [];
      }

      final list = (rawProviders as List)
          .map((json) => IdentityProvider.fromJson(json))
          .toList();
      if (PlatformInfos.isCupertinoStyle) {
        list.sort((a, b) => a.brand == 'apple' ? -1 : 1);
      }
      return list;
    } catch (e) {
      // No SSO flow found or other error
      return null;
    }
  }

  /// Logs in with [token] in the full screen dialog. When the login worked on
  /// the server but the account could not be stored, the login was undone: the
  /// user is told and the result is an error, so they can try again.
  @visibleForTesting
  Future<SsoLoginState> loginWithToken(
    LoginSessions sessions,
    Client client,
    String token, {
    String type = LoginType.mLoginToken,
  }) async {
    final dialogResult = await TwakeDialog.showStreamDialogFullScreen(
      account: client,
      future: () async => sessions.trackLogin(
        client,
        () => client.login(
          type,
          token: token,
          initialDeviceDisplayName: PlatformInfos.clientName,
        ),
        // The SSO logout is offered for every token login, JWT included.
        loginType: LoginType.mLoginToken,
      ),
    );
    if (dialogResult == null) return SsoLoginState.success;
    if (dialogResult is ClientLoginStateEvent &&
        !dialogResult.multipleAccountLoginType.isFailure) {
      return SsoLoginState.success;
    }
    // A login that threw closes the dialog with its error.
    showLoginFailedSnackBar(
      dialogResult is ClientLoginStateEvent ? dialogResult.error : dialogResult,
    );
    return SsoLoginState.error;
  }

  Future<SsoLoginState> handleTokenFromRegistrationSite({
    required LoginSessions sessions,
    required String uri,
  }) async {
    try {
      final token = Uri.parse(uri).queryParameters['loginToken'];
      Logs().d("ConnectPageMixin: handleTokenFromRegistrationSite: got token");
      if (token == null || token.isEmpty == true) {
        return SsoLoginState.tokenEmpty;
      }
      final client = await sessions.loginClient();
      return await loginWithToken(sessions, client, token);
    } catch (e) {
      Logs().e(
        'ConnectPageMixin:: handleTokenFromRegistrationSite(): error: $e',
      );
      showLoginFailedSnackBar(e);
      return SsoLoginState.error;
    }
  }
}
