import 'package:twake_chat/data/drive/datasources_impl/sso_refresh_token_store.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/twake_sso_source.provider.dart';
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
import 'package:twake_chat/domain/drive/policy/sso_homeserver_policy.dart';
import 'package:twake_chat/providers/sso_token_vault_provider.dart';
import 'package:twake_chat/pages/connect/connect_page.dart';
import 'package:twake_chat/pages/connect/sso_login_state.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/presentation/model/client_login_state_event.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import 'package:matrix/matrix.dart';

typedef OnSAASRegistrationTimeoutCallback = void Function();
typedef OnSAASRegistrationErrorCallback = void Function(Object?);

mixin ConnectPageMixin {
  static const saasRegistrationTimeout = Duration(seconds: 120);

  static const windowNameValue = '_self';

  static const _ssoHomeserver = SsoHomeserverPolicy();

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

  static String _getRedirectUrlScheme(String redirectUrl) {
    return Uri.parse(redirectUrl).scheme;
  }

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
  }) async {
    // Read before the await: `loginClient` waits for the cleanup retries and
    // the screen may be gone by then.
    final container = ProviderScope.containerOf(context, listen: false);
    final client = await container.read(loginSessionsProvider).loginClient();
    final homeserver = client.homeserver?.toString() ?? '';
    if (homeserver.isEmpty) {
      throw StateError('Homeserver is not configured for SSO');
    }
    return webAuthenticate(homeserver: homeserver, id: id);
  }

  /// Runs the SSO flow of [homeserver] with the identity provider [id] and
  /// returns the callback URL, which carries the `loginToken`.
  static Future<String> webAuthenticate({
    required String homeserver,
    required String id,
  }) {
    final redirectUrl = _generateRedirectUrl(homeserver);
    final url = _getAuthenticateUrl(
      homeserver: homeserver,
      id: id,
      redirectUrl: redirectUrl,
    );
    return FlutterWebAuth2.authenticate(
      url: url,
      callbackUrlScheme: _getRedirectUrlScheme(redirectUrl),
      options: const FlutterWebAuth2Options(
        intentFlags: ephemeralIntentFlags,
        windowName: windowNameValue,
      ),
    );
  }

  Future<SsoLoginState> ssoLoginAction({
    required BuildContext context,
    required String id,
  }) async {
    return ssoLoginActionMobile(context: context, id: id);
  }

  Future<SsoLoginState> ssoLoginActionMobile({
    required BuildContext context,
    required String id,
  }) async {
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      // The Drive of the homeserver being signed in to, not the active
      // account's: this login may add another account.
      final config = _loginSummaryOf(context).twakeDriveConfig;
      final signsInOnce = _signsInOnce(context, config);
      final issuer = config.ssoUrl;
      final sessions = _sessionsOf(context);
      final client = await sessions.loginClient();
      // `loginClient` waits for the cleanup retries: the user may have left.
      if (!context.mounted) return SsoLoginState.error;
      final tokens = signsInOnce && _ssoHomeserver.mayTake(client.homeserver)
          ? await _ssoTokensFor(container, config, client)
          : null;
      if (!context.mounted) return SsoLoginState.error;
      final String token;
      if (tokens != null) {
        token = tokens.value;
      } else {
        final result = await authenticateWithWebAuth(context: context, id: id);
        if (!context.mounted) return SsoLoginState.error;
        final loginToken = Uri.parse(result).queryParameters['loginToken'];
        if (loginToken == null || loginToken.isEmpty) {
          showLoginFailedSnackBar(null);
          return SsoLoginState.tokenEmpty;
        }
        token = loginToken;
      }
      final state = await loginWithToken(
        sessions,
        client,
        token,
        type: tokens != null
            ? AppConstants.jwtLoginType
            : LoginType.mLoginToken,
        stillTakesToken: tokens == null
            ? null
            : () => _ssoHomeserver.takes(client.homeserver, tokens),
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

  /// The tokens of a sign-in at the Twake SSO, or null when [client] is not
  /// the homeserver of the domain of the person: it then logs in on the web.
  Future<DriveIdToken?> _ssoTokensFor(
    ProviderContainer container,
    DriveConfig config,
    Client client,
  ) async {
    final tokens = await container
        .read(twakeSsoSourceProvider(config))
        .signIn();
    if (_ssoHomeserver.takes(client.homeserver, tokens)) return tokens;
    Logs().i(
      'ConnectPageMixin:: ssoLoginActionMobile(): not the homeserver of the '
      'domain of the person, web login',
    );
    return null;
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
  /// choice of identity provider, and when the homeserver is the one of the
  /// person's domain ([SsoHomeserverPolicy]). Otherwise the login goes through
  /// the homeserver SSO, with the provider the user chose.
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

  static String _generateRedirectUrl(String homeserver) {
    return '${AppConfig.appOpenUrlScheme.toLowerCase()}://login';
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
    bool Function()? stillTakesToken,
  }) async {
    final dialogResult = await TwakeDialog.showStreamDialogFullScreen(
      account: client,
      future: () async => sessions.trackLogin(
        client,
        () {
          // Read again at the last moment: the login waited for cleanups.
          if (stillTakesToken != null && !stillTakesToken()) {
            throw StateError('the homeserver of the login changed');
          }
          return client.login(
            type,
            token: token,
            initialDeviceDisplayName: PlatformInfos.clientName,
          );
        },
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
