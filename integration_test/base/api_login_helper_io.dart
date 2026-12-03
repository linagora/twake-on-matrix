import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:html/parser.dart';

import 'sticker_fixture.dart';

/// Drives the SSO OIDC flow (steps 1-7) over `dart:io` `HttpClient` and
/// returns a one-time login token that can be handed to
/// `/onAuthRedirect?loginToken=…` to complete authentication inside the app.
Future<String> fetchAuthToken({
  required String username,
  required String password,
}) async {
  const endpoints = _SsoEndpoints.fromEnvironment();
  final credentials = _Credentials(username: username, password: password);

  final client = HttpClient()..autoUncompress = true;
  try {
    final redirect = await _fetchOidcRedirect(client, endpoints);
    final authorizeUri = _buildAuthorizeUri(endpoints, redirect.params);
    final form = await _fetchSsoAuthorizeForm(
      client: client,
      authorizeUri: authorizeUri,
      endpoints: endpoints,
    );
    final submitResult = await _submitSsoCredentials(
      client: client,
      authorizeUri: authorizeUri,
      form: form,
      credentials: credentials,
    );
    return await _exchangeCodeForLoginToken(
      client: client,
      endpoints: endpoints,
      redirect: redirect,
      submitResult: submitResult,
    );
  } finally {
    client.close(force: true);
  }
}

/// Sends a Matrix message as the configured receiver account via the
/// Client-Server API. Used by tests that need the receiving side to emit a
/// message while the primary account is logged in from the UI.
///
/// [roomId] overrides the CICD `GroupID` dart-define so a test-created
/// fixture room receives the event instead of a stale staging room.
Future<void> sendMessageAsReceiver({required String message, String? roomId}) =>
    sendMessagesAsReceiver(messages: [message], roomId: roomId);

/// Sends several events with one receiver login. Join + send share a cached
/// access token so a single Patrol process does not hit SSO twice.
Future<void> sendMessagesAsReceiver({
  required List<String> messages,
  String? roomId,
}) async {
  const endpoints = _SsoEndpoints.fromEnvironment();
  const groupID = String.fromEnvironment('GroupID');
  final targetRoom = roomId ?? groupID;
  if (targetRoom.isEmpty) {
    throw StateError('Missing roomId and GroupID dart-define');
  }

  final client = HttpClient()..autoUncompress = true;
  try {
    final session = await _receiverSession(client, endpoints);
    for (final message in messages) {
      await _putMatrixMessage(
        client: client,
        session: session,
        groupID: targetRoom,
        message: message,
      );
    }
  } finally {
    client.close(force: true);
  }
}

/// Sends an `m.sticker` event as the configured receiver. Twake cannot send
/// stickers itself, so tests use this to receive one like from Element.
Future<void> sendStickerAsReceiver({
  required String body,
  required String roomId,
}) async {
  const endpoints = _SsoEndpoints.fromEnvironment();
  final client = HttpClient()..autoUncompress = true;
  try {
    final session = await _receiverSession(client, endpoints);
    final contentUri = await _uploadMedia(
      client: client,
      session: session,
      bytes: stickerFixtureBytes,
      mimeType: stickerFixtureMimeType,
    );
    await _putMatrixEvent(
      client: client,
      session: session,
      groupID: roomId,
      eventType: 'm.sticker',
      content: stickerFixtureContent(body: body, url: contentUri),
    );
  } finally {
    client.close(force: true);
  }
}

/// Uploads [file] as the configured receiver and sends it to [roomId] as an
/// `m.room.message` of [msgtype], like a file sent from another client.
/// Returns the event id.
Future<String> sendMediaAsReceiver({
  required String roomId,
  required String msgtype,
  required ReceiverMediaFile file,
}) async {
  const endpoints = _SsoEndpoints.fromEnvironment();
  final client = HttpClient()..autoUncompress = true;
  try {
    final session = await _receiverSession(client, endpoints);
    final contentUri = await _uploadMedia(
      client: client,
      session: session,
      bytes: file.bytes,
      mimeType: file.mimeType,
    );
    final thumbnail = file.thumbnail;
    final thumbnailUri = thumbnail == null
        ? null
        : await _uploadMedia(
            client: client,
            session: session,
            bytes: thumbnail.bytes,
            mimeType: thumbnail.mimeType,
          );
    return await _putMatrixEvent(
      client: client,
      session: session,
      groupID: roomId,
      eventType: 'm.room.message',
      content: {
        'msgtype': msgtype,
        'body': file.name,
        'filename': file.name,
        'url': contentUri,
        'info': {
          'mimetype': file.mimeType,
          'size': file.bytes.length,
          ...file.info,
          if (thumbnail != null && thumbnailUri != null) ...{
            'thumbnail_url': thumbnailUri,
            'thumbnail_info': {
              'mimetype': thumbnail.mimeType,
              'size': thumbnail.bytes.length,
              ...thumbnail.info,
            },
          },
        },
      },
    );
  } finally {
    client.close(force: true);
  }
}

class ReceiverMediaFile {
  const ReceiverMediaFile({
    required this.name,
    required this.bytes,
    required this.mimeType,
    this.info = const {},
    this.thumbnail,
  });

  final String name;
  final Uint8List bytes;
  final String mimeType;
  final Map<String, Object?> info;
  final ReceiverMediaFile? thumbnail;
}

Future<String> _uploadMedia({
  required HttpClient client,
  required _MatrixSession session,
  required Uint8List bytes,
  required String mimeType,
}) async {
  final uploadUri = _matrixBase(
    session.endpoints.matrixURL,
  ).replace(path: '/_matrix/media/v3/upload');
  final request = await client.postUrl(uploadUri);
  request.headers
    ..set(HttpHeaders.contentTypeHeader, mimeType)
    ..set(HttpHeaders.authorizationHeader, 'Bearer ${session.accessToken}')
    ..set(HttpHeaders.userAgentHeader, _userAgent);
  request.contentLength = bytes.length;
  request.add(bytes);
  final response = await request.close();
  final responseBody = await utf8.decoder.bind(response).join();
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception(
      'Receiver media upload failed [status=${response.statusCode}] '
      'body=$responseBody',
    );
  }
  return (jsonDecode(responseBody) as Map<String, dynamic>)['content_uri']
      as String;
}

/// Makes the configured receiver join [roomId] after the primary account
/// invited it. Used by mobile group scenarios that create their own room.
Future<void> ensureReceiverJoined({required String roomId}) async {
  const endpoints = _SsoEndpoints.fromEnvironment();
  final client = HttpClient()..autoUncompress = true;
  try {
    final session = await _receiverSession(client, endpoints);
    final (status, body) = await _authorizedRequest(
      client: client,
      session: session,
      method: 'POST',
      pathSegments: ['rooms', roomId, 'join'],
    );
    if (status < 200 || status >= 300) {
      throw Exception(
        'Receiver join failed [status=$status] '
        'body=${body.substring(0, body.length.clamp(0, 300))}',
      );
    }
  } finally {
    client.close(force: true);
  }
}

/// Calls the Client-Server API as the configured receiver and returns the
/// decoded answer. Throws on any status but 2xx.
Future<Map<String, dynamic>> requestAsReceiver(
  String method,
  List<String> pathSegments, {
  Map<String, Object?>? body,
}) async {
  const endpoints = _SsoEndpoints.fromEnvironment();
  final client = HttpClient()..autoUncompress = true;
  try {
    final session = await _receiverSession(client, endpoints);
    final (status, answer) = await _authorizedRequest(
      client: client,
      session: session,
      method: method,
      pathSegments: pathSegments,
      body: body,
    );
    if (status < 200 || status >= 300) {
      throw Exception(
        'Receiver $method ${pathSegments.join('/')} failed [status=$status] '
        'body=${answer.substring(0, answer.length.clamp(0, 300))}',
      );
    }
    return jsonDecode(answer) as Map<String, dynamic>;
  } finally {
    client.close(force: true);
  }
}

/// A second API session of the primary account, owned by the test.
class PrimaryExtraSession {
  const PrimaryExtraSession._(this._session, this.deviceId);

  final _MatrixSession _session;
  final String deviceId;

  Future<(int, String)> _send(String method, List<String> pathSegments) =>
      _sendAs(_session, method, pathSegments);

  Future<String?> fetchDisplayName() async {
    final (status, body) = await _send('GET', ['devices', deviceId]);
    if (status != HttpStatus.ok) {
      throw Exception('GET device failed [status=$status] body=$body');
    }
    return (jsonDecode(body) as Map<String, dynamic>)['display_name']
        as String?;
  }

  Future<bool> isSignedOut() async {
    final (status, _) = await _send('GET', ['account', 'whoami']);
    return status == HttpStatus.unauthorized;
  }

  /// No-op once the device was removed: its token is already revoked.
  Future<void> logout() => _logout(_session);
}

Future<(int, String)> _sendAs(
  _MatrixSession session,
  String method,
  List<String> pathSegments,
) async {
  final client = HttpClient();
  try {
    return await _authorizedRequest(
      client: client,
      session: session,
      method: method,
      pathSegments: pathSegments,
    );
  } finally {
    client.close(force: true);
  }
}

Future<void> _logout(_MatrixSession session) async {
  final (status, body) = await _sendAs(session, 'POST', ['logout']);
  if (status != HttpStatus.ok && status != HttpStatus.unauthorized) {
    throw Exception('Logout failed [status=$status] body=$body');
  }
}

Future<PrimaryExtraSession> loginPrimaryExtraSession({
  required String deviceDisplayName,
}) async {
  const endpoints = _SsoEndpoints.fromEnvironment();
  final client = HttpClient();
  try {
    final session = await _loginAs(
      client: client,
      endpoints: endpoints,
      credentials: const _Credentials(
        username: String.fromEnvironment('USERNAME'),
        password: String.fromEnvironment('PASSWORD'),
      ),
      deviceDisplayName: deviceDisplayName,
    );
    final deviceId = session.deviceId;
    if (deviceId == null) {
      await _logout(session);
      throw Exception('Login response missing device_id');
    }
    return PrimaryExtraSession._(session, deviceId);
  } finally {
    client.close(force: true);
  }
}

/// Another session of the primary account: "the web" of the same user, for
/// the thread scenarios of P2 (THR-M-07, THR-M-08). Kept for the run, like
/// the receiver session.
({_MatrixSession session, String userId})? _cachedPrimaryWeb;

Future<({_MatrixSession session, String userId})> _primaryWeb() async {
  final cached = _cachedPrimaryWeb;
  if (cached != null) return cached;
  final session = (await loginPrimaryExtraSession(
    deviceDisplayName: 'Thread scenarios (web)',
  ))._session;
  final (status, body) = await _sendAs(session, 'GET', ['account', 'whoami']);
  if (status != HttpStatus.ok) {
    throw Exception('whoami failed [status=$status] body=$body');
  }
  final userId =
      (jsonDecode(body) as Map<String, dynamic>)['user_id'] as String;
  return _cachedPrimaryWeb = (session: session, userId: userId);
}

/// [method] on [pathSegments] as the primary account on the web; the body
/// of the answer, or null when the server has nothing there (404).
Future<Map<String, dynamic>?> _asPrimaryWeb(
  String method,
  List<String> Function(String userId) pathSegments, {
  Map<String, Object?>? body,
}) async {
  final web = await _primaryWeb();
  final client = HttpClient()..autoUncompress = true;
  try {
    final (status, answer) = await _authorizedRequest(
      client: client,
      session: web.session,
      method: method,
      pathSegments: pathSegments(web.userId),
      body: body,
    );
    if (status == HttpStatus.notFound) return null;
    if (status < 200 || status >= 300) {
      throw Exception(
        '$method as primary failed [status=$status] '
        'body=${answer.substring(0, answer.length.clamp(0, 300))}',
      );
    }
    return jsonDecode(answer) as Map<String, dynamic>;
  } finally {
    client.close(force: true);
  }
}

/// Writes account data of the primary account from the web, as Twake Chat
/// web does for `app.twake.chat.thread_prefs`.
Future<void> putAccountDataAsPrimary({
  required String type,
  required Map<String, Object?> content,
}) => _asPrimaryWeb(
  'PUT',
  (userId) => ['user', userId, 'account_data', type],
  body: content,
);

/// What the server holds in an account data of the primary account.
Future<Map<String, dynamic>?> fetchAccountDataAsPrimary(String type) =>
    _asPrimaryWeb('GET', (userId) => ['user', userId, 'account_data', type]);

/// A global override push rule of the primary account, or null when the
/// server has none of that id.
Future<Map<String, dynamic>?> fetchOverrideRuleAsPrimary(String ruleId) =>
    _asPrimaryWeb('GET', (_) => ['pushrules', 'global', 'override', ruleId]);

/// Sets a state event from the web of the primary account.
Future<void> sendStateAsPrimary({
  required String roomId,
  required String eventType,
  required String stateKey,
  required Map<String, Object?> content,
}) => _asPrimaryWeb(
  'PUT',
  (_) => ['rooms', roomId, 'state', eventType, stateKey],
  body: content,
);

/// The profile of the primary account as the server holds it.
Future<Map<String, dynamic>?> fetchProfileAsPrimary() =>
    _asPrimaryWeb('GET', (userId) => ['profile', userId]);

/// Sets the display name of the primary account from the web.
Future<void> setDisplayNameAsPrimary(String? displayName) => _asPrimaryWeb(
  'PUT',
  (userId) => ['profile', userId, 'displayname'],
  body: {'displayname': displayName},
);

/// Uploads [file] and sets it as the avatar of the primary account from the
/// web.
Future<void> setAvatarAsPrimary(ReceiverMediaFile file) async {
  final web = await _primaryWeb();
  final client = HttpClient();
  try {
    final contentUri = await _uploadMedia(
      client: client,
      session: web.session,
      bytes: file.bytes,
      mimeType: file.mimeType,
    );
    await _asPrimaryWeb(
      'PUT',
      (userId) => ['profile', userId, 'avatar_url'],
      body: {'avatar_url': contentUri},
    );
  } finally {
    client.close(force: true);
  }
}

_MatrixSession? _cachedReceiverSession;

Future<_MatrixSession> _receiverSession(
  HttpClient client,
  _SsoEndpoints endpoints,
) async {
  final cached = _cachedReceiverSession;
  if (cached != null) return cached;

  return _cachedReceiverSession = await _loginAs(
    client: client,
    endpoints: endpoints,
    credentials: const _Credentials(
      username: String.fromEnvironment('Receiver'),
      password: String.fromEnvironment('ReceiverPass'),
    ),
  );
}

Future<_MatrixSession> _loginAs({
  required HttpClient client,
  required _SsoEndpoints endpoints,
  required _Credentials credentials,
  String? deviceDisplayName,
}) async {
  if (endpoints.ssoURL.isEmpty) {
    return _loginWithPassword(
      client: client,
      endpoints: endpoints,
      credentials: credentials,
      deviceDisplayName: deviceDisplayName ?? _deviceDisplayName,
    );
  }
  return _loginWithMLoginToken(
    client: client,
    endpoints: endpoints,
    loginToken: await fetchAuthToken(
      username: credentials.username,
      password: credentials.password,
    ),
    deviceDisplayName:
        deviceDisplayName ?? '${endpoints.chatURL}: $_deviceDisplayName',
  );
}

Future<(int, String)> _authorizedRequest({
  required HttpClient client,
  required _MatrixSession session,
  required String method,
  required List<String> pathSegments,
  Map<String, Object?>? body,
}) async {
  final uri = _matrixBase(
    session.endpoints.matrixURL,
  ).replace(pathSegments: ['_matrix', 'client', 'v3', ...pathSegments]);
  final request = await client.openUrl(method, uri);
  request.headers
    ..set(HttpHeaders.contentTypeHeader, 'application/json')
    ..set(HttpHeaders.authorizationHeader, 'Bearer ${session.accessToken}')
    ..set(HttpHeaders.userAgentHeader, _userAgent);
  if (body != null) {
    request.write(jsonEncode(body));
  } else if (method == 'POST') {
    request.write('{}');
  }
  final response = await request.close();
  return (response.statusCode, await utf8.decoder.bind(response).join());
}

Future<_MatrixSession> _loginWithPassword({
  required HttpClient client,
  required _SsoEndpoints endpoints,
  required _Credentials credentials,
  required String deviceDisplayName,
}) async {
  final loginUri = _matrixBase(
    endpoints.matrixURL,
  ).replace(path: '/_matrix/client/v3/login');
  final request = await client.postUrl(loginUri);
  request.headers
    ..set(HttpHeaders.contentTypeHeader, 'application/json')
    ..set(HttpHeaders.userAgentHeader, _userAgent)
    ..set('Origin', 'https://${endpoints.chatURL}');
  request.write(
    jsonEncode({
      'identifier': {'type': 'm.id.user', 'user': credentials.username},
      'initial_device_display_name': deviceDisplayName,
      'password': credentials.password,
      'type': 'm.login.password',
    }),
  );
  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception(
      'm.login.password failed [status=${response.statusCode}] '
      'body=${body.substring(0, body.length.clamp(0, 300))}',
    );
  }
  final json = jsonDecode(body) as Map<String, dynamic>;
  final accessToken = json['access_token'] as String?;
  if (accessToken == null) {
    throw Exception('Login response missing access_token: $body');
  }
  return _MatrixSession(
    endpoints: endpoints,
    accessToken: accessToken,
    deviceId: json['device_id'] as String?,
  );
}

// ---------------------------------------------------------------------------
// Configuration value types — collapse the 3 SSO URLs (matrix / sso / chat)
// and the user credentials into single args so private helpers stay under
// CodeScene's primitive-obsession / arg-count thresholds.
// ---------------------------------------------------------------------------

class _SsoEndpoints {
  const _SsoEndpoints({
    required this.matrixURL,
    required this.ssoURL,
    required this.chatURL,
  });

  const _SsoEndpoints.fromEnvironment()
    : matrixURL = const String.fromEnvironment('MATRIX_URL'),
      ssoURL = const String.fromEnvironment('SSO_URL'),
      chatURL = const String.fromEnvironment('CHAT_URL');

  final String matrixURL;
  final String ssoURL;
  final String chatURL;
}

class _Credentials {
  const _Credentials({required this.username, required this.password});
  final String username;
  final String password;
}

/// Authenticated Matrix session — the access token plus the endpoints needed
/// to reach `${matrixURL}` for follow-up calls.
class _MatrixSession {
  const _MatrixSession({
    required this.endpoints,
    required this.accessToken,
    this.deviceId,
  });
  final _SsoEndpoints endpoints;
  final String accessToken;
  final String? deviceId;
}

/// Base URI for the Matrix client-server API.
///
/// Accepts either a bare host (`matrix.example.com`, defaulting to https — the
/// staging convention) or a full URL (`http://10.0.2.2`, used when the suite
/// runs against a locally-provisioned Synapse through the Android emulator's
/// host-loopback alias).
Uri _matrixBase(String matrixURL) {
  final parsed = Uri.parse(matrixURL);
  return parsed.hasScheme ? parsed : Uri(scheme: 'https', host: matrixURL);
}

// ---------------------------------------------------------------------------
// OIDC flow — private step helpers
// ---------------------------------------------------------------------------

/// Result of step 1: GET matrix `/sso/redirect` with `redirects=false` and
/// capture the Location's query-params + the `oidc_session` cookie.
class _OidcRedirect {
  const _OidcRedirect({required this.params, required this.oidcSession});
  final Map<String, String> params;
  final String? oidcSession;
}

Future<_OidcRedirect> _fetchOidcRedirect(
  HttpClient client,
  _SsoEndpoints endpoints,
) async {
  final redirectUri = Uri.https(
    endpoints.matrixURL,
    '/_matrix/client/r0/login/sso/redirect/oidc-twake',
    {
      'redirectUrl':
          'https://${endpoints.chatURL}/web/auth.html'
          '?homeserver=https://${endpoints.matrixURL}',
    },
  );

  final request = await client.getUrl(redirectUri);
  request.followRedirects = false;
  _setCommonBrowserHeaders(request, endpoints.matrixURL);
  final response = await request.close();

  final location = response.headers.value('location');
  if (location == null) {
    throw Exception('No redirect location found in first response');
  }
  return _OidcRedirect(
    params: Uri.parse(location).queryParameters,
    oidcSession: _extractCookie(response.headers['set-cookie'], 'oidc_session'),
  );
}

Uri _buildAuthorizeUri(_SsoEndpoints endpoints, Map<String, String> params) =>
    Uri.https(endpoints.ssoURL, '/oauth2/authorize', {
      'response_type': params['response_type'],
      'client_id': params['client_id'],
      'redirect_uri': params['redirect_uri'],
      'scope': params['scope'],
      'state': params['state'],
      'nonce': params['nonce'],
      'code_challenge_method': params['code_challenge_method'],
      'code_challenge': params['code_challenge'],
    });

/// Result of step 2: GET SSO `/authorize` and parse the hidden HTML form.
class _SsoAuthorizeForm {
  const _SsoAuthorizeForm({
    required this.token,
    required this.url,
    required this.skin,
    required this.lemonldappdata,
  });
  final String token;
  final String url;
  final String skin;
  final String? lemonldappdata;
}

Future<_SsoAuthorizeForm> _fetchSsoAuthorizeForm({
  required HttpClient client,
  required Uri authorizeUri,
  required _SsoEndpoints endpoints,
}) async {
  final request = await client.getUrl(authorizeUri);
  request.followRedirects = false;
  _setCommonBrowserHeaders(request, endpoints.matrixURL);
  final response = await request.close();

  final lemonldappdata = _extractCookie(
    response.headers['set-cookie'],
    'lemonldappdata',
  );
  final body = await utf8.decoder.bind(response).join();
  final doc = parse(body);
  final token = doc.querySelector('input[name=token]')?.attributes['value'];
  final url = doc.querySelector('input[name=url]')?.attributes['value'];
  final skin =
      doc.querySelector('input[name=skin]')?.attributes['value'] ?? 'twake';
  if (token == null) {
    throw Exception('Token not found in HTML form');
  }
  if (url == null) {
    throw Exception('url not found in HTML form');
  }
  return _SsoAuthorizeForm(
    token: token,
    url: url,
    skin: skin,
    lemonldappdata: lemonldappdata,
  );
}

/// Result of step 3: POST credentials to SSO `/authorize` and capture the
/// 302 Location's `code` / `session_state` + the `lemonldap` cookie.
class _SsoSubmitResult {
  const _SsoSubmitResult({
    required this.code,
    required this.sessionState,
    required this.lemonldap,
  });
  final String code;
  final String? sessionState;
  final String? lemonldap;
}

Future<_SsoSubmitResult> _submitSsoCredentials({
  required HttpClient client,
  required Uri authorizeUri,
  required _SsoAuthorizeForm form,
  required _Credentials credentials,
}) async {
  final request = await client.postUrl(authorizeUri);
  request.followRedirects = false;
  request.headers
    ..set('Sec-Fetch-Mode', 'navigate')
    ..set(HttpHeaders.refererHeader, authorizeUri.toString())
    ..set('Sec-Fetch-Site', 'same-origin')
    ..set('Origin', 'https://${authorizeUri.host}')
    ..set(HttpHeaders.contentTypeHeader, 'application/x-www-form-urlencoded')
    ..set(
      HttpHeaders.cookieHeader,
      _joinCookies({'lemonldappdata': form.lemonldappdata}),
    )
    ..set(HttpHeaders.userAgentHeader, _userAgent);
  request.write(
    Uri(
      queryParameters: {
        'url': form.url,
        'timezone': '7',
        'skin': form.skin,
        'token': form.token,
        'user': credentials.username,
        'password': credentials.password,
      },
    ).query,
  );
  final response = await request.close();

  final location = response.headers.value('location');
  if (location == null) {
    final body = await utf8.decoder.bind(response).join();
    final errorDoc = parse(body);
    final errorSpan = errorDoc.querySelector('[trspan]');
    final errorMsg = errorSpan?.text ?? 'unknown';
    throw Exception(
      'OIDC login POST failed [status=${response.statusCode}]: '
      'LemonLDAP error="$errorMsg". '
      'If using staging accounts, remove SSO_URL from your env file '
      '(see .env.staging.example). '
      'body=${body.substring(0, body.length.clamp(0, 200))}',
    );
  }
  final params = Uri.parse(location).queryParameters;
  final code = params['code'];
  if (code == null) {
    throw Exception(
      'No code in redirect after login POST – likely wrong credentials.',
    );
  }
  return _SsoSubmitResult(
    code: code,
    sessionState: params['session_state'],
    lemonldap: _extractCookie(response.headers['set-cookie'], 'lemonldap'),
  );
}

Future<String> _exchangeCodeForLoginToken({
  required HttpClient client,
  required _SsoEndpoints endpoints,
  required _OidcRedirect redirect,
  required _SsoSubmitResult submitResult,
}) async {
  final callbackUri =
      Uri.https(endpoints.matrixURL, '/_synapse/client/oidc/callback', {
        'code': submitResult.code,
        'session_state': submitResult.sessionState,
        'state': redirect.params['state'],
      });
  final request = await client.getUrl(callbackUri);
  request.followRedirects = false;
  request.headers
    ..set(HttpHeaders.userAgentHeader, _userAgent)
    ..set(
      HttpHeaders.cookieHeader,
      _joinCookies({
        'oidc_session': redirect.oidcSession,
        'oidc_session_no_samesite': redirect.oidcSession,
        'lemonldap': submitResult.lemonldap,
      }),
    );
  final response = await request.close();

  final loginToken = await _extractLoginTokenFromResponse(response);
  if (loginToken == null) {
    throw Exception('Could not extract loginToken from OIDC callback');
  }
  return loginToken;
}

Future<String?> _extractLoginTokenFromResponse(
  HttpClientResponse response,
) async {
  final location = response.headers.value('location');
  if (location != null) {
    return Uri.parse(location).queryParameters['loginToken'];
  }
  final body = await utf8.decoder.bind(response).join();
  return RegExp(r'loginToken=([^"&\s]+)').firstMatch(body)?.group(1);
}

// ---------------------------------------------------------------------------
// Matrix Client-Server helpers (receiver-side messaging)
// ---------------------------------------------------------------------------

Future<_MatrixSession> _loginWithMLoginToken({
  required HttpClient client,
  required _SsoEndpoints endpoints,
  required String loginToken,
  required String deviceDisplayName,
}) async {
  final loginUri = _matrixBase(
    endpoints.matrixURL,
  ).replace(path: '/_matrix/client/v3/login');
  final request = await client.postUrl(loginUri);
  request.headers
    ..set(HttpHeaders.contentTypeHeader, 'application/json')
    ..set(HttpHeaders.userAgentHeader, _userAgent)
    ..set('Origin', 'https://${endpoints.chatURL}');
  request.write(
    jsonEncode({
      'initial_device_display_name': deviceDisplayName,
      'token': loginToken,
      'type': 'm.login.token',
    }),
  );
  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception(
      'm.login.token failed [status=${response.statusCode}] '
      'body=${body.substring(0, body.length.clamp(0, 300))}',
    );
  }
  final json = jsonDecode(body) as Map<String, dynamic>;
  final accessToken = json['access_token'] as String?;
  if (accessToken == null) {
    throw Exception('Login response missing access_token: $body');
  }
  return _MatrixSession(
    endpoints: endpoints,
    accessToken: accessToken,
    deviceId: json['device_id'] as String?,
  );
}

Future<void> _putMatrixMessage({
  required HttpClient client,
  required _MatrixSession session,
  required String groupID,
  required String message,
}) => _putMatrixEvent(
  client: client,
  session: session,
  groupID: groupID,
  eventType: 'm.room.message',
  content: {'msgtype': 'm.text', 'body': message},
);

/// Sends one event of [eventType] with [content] as the configured receiver
/// and returns its event id. Thread scenarios use it to post a root and its
/// thread replies from "another client", the way the web does.
Future<String> sendEventAsReceiver({
  required String roomId,
  required String eventType,
  required Map<String, Object?> content,
}) async {
  const endpoints = _SsoEndpoints.fromEnvironment();
  final client = HttpClient()..autoUncompress = true;
  try {
    final session = await _receiverSession(client, endpoints);
    return await _putMatrixEvent(
      client: client,
      session: session,
      groupID: roomId,
      eventType: eventType,
      content: content,
    );
  } finally {
    client.close(force: true);
  }
}

/// Returns the event id the server gave to the event.
Future<String> _putMatrixEvent({
  required HttpClient client,
  required _MatrixSession session,
  required String groupID,
  required String eventType,
  required Map<String, Object?> content,
}) async {
  final endpoints = session.endpoints;
  // Matrix `PUT /send/{eventType}/{txnId}` uses a per-request transaction ID
  // for idempotency. Format: `<chatURL>: <device> <sep> <epoch_ms>`.
  final txnId =
      '${endpoints.chatURL}: $_deviceDisplayName $_txnIdSeparator'
      '${DateTime.now().millisecondsSinceEpoch}';
  // `groupID` is a full Matrix room ID (`!localpart:server`). Build the
  // path from segments so `!` and `:` are encoded once, matching the
  // Client-Server spec without double-encoding.
  final sendUri = _matrixBase(endpoints.matrixURL).replace(
    pathSegments: [
      '_matrix',
      'client',
      'v3',
      'rooms',
      groupID,
      'send',
      eventType,
      txnId,
    ],
  );
  final request = await client.putUrl(sendUri);
  request.headers
    ..set(HttpHeaders.contentTypeHeader, 'application/json')
    ..set(HttpHeaders.authorizationHeader, 'Bearer ${session.accessToken}')
    ..set(HttpHeaders.userAgentHeader, _userAgent)
    ..set('Origin', 'https://${endpoints.chatURL}');
  request.write(jsonEncode(content));
  final response = await request.close();
  final body = await utf8.decoder.bind(response).join();
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception(
      'Receiver send failed [status=${response.statusCode}] '
      'body=${body.substring(0, body.length.clamp(0, 300))}',
    );
  }
  return (jsonDecode(body) as Map<String, dynamic>)['event_id'] as String;
}

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

/// Device display-name used in both `initial_device_display_name` (login) and
/// the transaction-ID prefix (send). Keeps server-side logs consistent and
/// avoids duplicating the string literal.
const _deviceDisplayName = 'Chrome on Web';

/// Arbitrary separator between the human-readable txnId prefix and the
/// epoch-ms suffix. No semantic meaning — it simply makes test-originated
/// messages easy to grep in server logs.
const _txnIdSeparator = '-9-';

const _userAgent =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/138.0.0.0 Safari/537.36';

void _setCommonBrowserHeaders(HttpClientRequest request, String host) {
  request.headers
    ..set(HttpHeaders.connectionHeader, 'close')
    ..set('Sec-Fetch-Mode', 'navigate')
    ..set('Sec-Fetch-Site', 'same-site')
    ..set('Sec-Fetch-Dest', 'document')
    ..set(HttpHeaders.hostHeader, host)
    ..set(HttpHeaders.userAgentHeader, _userAgent)
    ..set(
      HttpHeaders.acceptHeader,
      'text/html,application/xhtml+xml,application/xml;q=0.9,'
      'image/avif,image/webp,image/apng,*/*;q=0.8,'
      'application/signed-exchange;v=b3;q=0.7',
    )
    ..set('Upgrade-Insecure-Requests', '1');
}

/// Joins a name→value cookie map into a single `Cookie` header value,
/// silently dropping entries whose value is `null` so the header never
/// contains the literal string `"null"`.
String _joinCookies(Map<String, String?> cookies) => cookies.entries
    .where((e) => e.value != null)
    .map((e) => '${e.key}=${e.value}')
    .join('; ');

String? _extractCookie(List<String>? cookies, String name) {
  if (cookies == null) return null;
  for (final cookie in cookies) {
    final match = RegExp('$name=([^;&]+)').firstMatch(cookie);
    if (match != null) return match.group(1);
  }
  return null;
}
