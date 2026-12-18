import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/data/calendar/calendar_intent_source.dart';

/// How the Calendar intent page ended. A route popped without one (back
/// gesture) is a cancel.
sealed class CalendarIntentOutcome {
  const CalendarIntentOutcome();
}

final class CalendarIntentDone extends CalendarIntentOutcome {
  const CalendarIntentDone({this.eventId});

  final String? eventId;
}

final class CalendarIntentCancelled extends CalendarIntentOutcome {
  const CalendarIntentCancelled();
}

final class CalendarIntentError extends CalendarIntentOutcome {
  const CalendarIntentError(this.reason);

  final String reason;
}

/// Shows the Calendar service page of [intent] full screen and speaks the
/// cozy intent protocol with it (`ready` → answer, `readyToUse`, `done`,
/// `cancel`, `error`).
///
/// The service refuses to run unframed: the WebView shows a wrapper page at
/// the intent client origin that frames it and relays its messages.
class CalendarIntentPage extends StatefulWidget {
  const CalendarIntentPage({
    super.key,
    required this.intent,
    required this.attendees,
    this.ssoIssuer,
  });

  final CalendarIntent intent;
  final List<String> attendees;

  /// The Twake SSO, opened in this WebView by "Sign in" so the service can
  /// sign in silently in its frame.
  final Uri? ssoIssuer;

  @override
  State<CalendarIntentPage> createState() => _CalendarIntentPageState();
}

class _CalendarIntentPageState extends State<CalendarIntentPage> {
  static const _handlerName = 'calendarIntentMessage';
  static const _readyTimeout = Duration(seconds: 30);
  static const _ignoredKinds = {
    'resize',
    'resizeClient',
    'hideCross',
    'showCross',
  };

  InAppWebViewController? _controller;
  Timer? _readyTimer;
  bool _loading = true;
  String? _error;
  bool _finished = false;
  bool _onSsoPage = false;

  /// `https://host[:port]` of the intent client, null when invalid.
  late final String? _clientOrigin = _OriginOf.https(widget.intent.client);

  late final String? _ssoOrigin = _OriginOf.https(
    widget.ssoIssuer?.toString() ?? '',
  );

  late final String? _ssoDomain = _OriginOf.registrableDomain(_ssoOrigin);

  late final String? _wrapperHtml = _OriginOf.web(widget.intent.href) == null
      ? null
      : _CalendarIntentWrapper(
          href: widget.intent.href,
          handlerName: _handlerName,
        ).html;

  WebUri? get _wrapperBaseUrl {
    final origin = _clientOrigin;
    return origin == null ? null : WebUri('$origin/');
  }

  bool get _canLoadWrapper => _wrapperBaseUrl != null && _wrapperHtml != null;

  String get _prefix => 'intent-${widget.intent.intentId}:';

  @override
  void initState() {
    super.initState();
    if (_canLoadWrapper) {
      _startReadyTimer();
    } else {
      Logs().e('CalendarIntentPage: no valid client or service page');
      _loading = false;
      _error = 'Calendar sent no valid client.';
    }
  }

  @override
  void dispose() {
    _readyTimer?.cancel();
    super.dispose();
  }

  void _startReadyTimer() {
    _readyTimer?.cancel();
    _readyTimer = Timer(_readyTimeout, _onReadyTimeout);
  }

  void _onReadyTimeout() {
    Logs().w('CalendarIntentPage: Calendar was not ready in time');
    _showError('Calendar did not answer in time.');
  }

  void _showError(String message) {
    _readyTimer?.cancel();
    if (!mounted || _finished) return;
    setState(() {
      _loading = false;
      _error = message;
    });
  }

  void _finish(CalendarIntentOutcome outcome) {
    if (_finished || !mounted) return;
    _finished = true;
    _readyTimer?.cancel();
    Navigator.of(context).pop(outcome);
  }

  /// Loads the SSO top-level in this WebView, so its session cookie is there
  /// when the service signs in silently (`prompt=none`) in its frame.
  Future<void> _openSsoSignIn() async {
    final sso = _ssoOrigin;
    if (sso == null || _finished) return;
    _enterSsoPage();
    await _controller?.loadUrl(urlRequest: URLRequest(url: WebUri(sso)));
  }

  void _enterSsoPage() {
    _readyTimer?.cancel();
    if (!mounted || _onSsoPage) return;
    setState(() {
      _onSsoPage = true;
      _loading = false;
      _error = null;
    });
  }

  Future<void> _reloadWrapper() async {
    final baseUrl = _wrapperBaseUrl;
    final html = _wrapperHtml;
    if (baseUrl == null || html == null || _finished) return;
    setState(() {
      _onSsoPage = false;
      _loading = true;
      _error = null;
    });
    _startReadyTimer();
    await _controller?.loadData(
      data: html,
      baseUrl: baseUrl,
      historyUrl: baseUrl,
    );
  }

  Future<void> _onJsMessage(List<dynamic> args) async {
    if (_onSsoPage || args.isEmpty || args.first is! String) return;
    final raw = args.first as String;
    // The wrapper filters on the service frame and origin; this checks the
    // wrapper itself is still the top-level page.
    final url = (await _controller?.getUrl())?.uriValue;
    if (!mounted || url == null || !_isClientOrigin(url)) {
      Logs().w('CalendarIntentPage: message from a foreign page dropped');
      return;
    }
    final type = _typeOf(raw);
    if (type == null || !type.startsWith(_prefix)) {
      Logs().d('CalendarIntentPage: ignored message of another intent');
      return;
    }
    final kind = type.substring(_prefix.length);
    Logs().d('CalendarIntentPage: message $kind');
    switch (kind) {
      case 'ready':
        await _sendAnswer();
      case 'readyToUse':
        _readyTimer?.cancel();
        setState(() => _loading = false);
      // Calendar answers `done` with a null document when closed unsaved.
      case 'done' when (jsonDecode(raw) as Map)['document'] == null:
        _finish(const CalendarIntentCancelled());
      case 'done':
        _finish(CalendarIntentDone(eventId: _eventIdOf(raw)));
      case 'cancel':
        _finish(const CalendarIntentCancelled());
      case 'error':
        Logs().w('CalendarIntentPage: Calendar reported an error');
        _finish(const CalendarIntentError('Calendar reported an error'));
      case _ when _ignoredKinds.contains(kind):
        break;
      default:
        Logs().d('CalendarIntentPage: ignored message $kind');
    }
  }

  bool _isClientOrigin(Uri url) =>
      _OriginOf.web(url) != null && url.origin == _clientOrigin;

  Map<String, dynamic>? _decode(String raw) {
    try {
      final json = jsonDecode(raw);
      return json is Map<String, dynamic> ? json : null;
    } on FormatException {
      return null;
    }
  }

  String? _typeOf(String raw) {
    final type = _decode(raw)?['type'];
    return type is String ? type : null;
  }

  /// `document` as a string, else its `uid`, else `data.uid`, else
  /// `event.uid`.
  String? _eventIdOf(String raw) {
    final map = _decode(raw);
    if (map == null) return null;
    final document = map['document'];
    if (document is String) return document;
    return _uidOf(document) ?? _uidOf(map['data']) ?? _uidOf(map['event']);
  }

  String? _uidOf(Object? value) {
    if (value is! Map) return null;
    final uid = value['uid'];
    return uid is String ? uid : null;
  }

  Future<void> _sendAnswer() async {
    // Embedded unquoted: a JSON object is a valid JS object literal, so the
    // service gets an object in `event.data`, not a string.
    final payload = jsonEncode({'attendees': widget.attendees});
    Logs().d('CalendarIntentPage: answer sent');
    await _controller?.evaluateJavascript(
      source: 'window.__calendarAnswer($payload);',
    );
  }

  Future<NavigationActionPolicy> _onNavigation(
    InAppWebViewController controller,
    NavigationAction action,
  ) async {
    final url = action.request.url?.uriValue;
    if (url == null) return NavigationActionPolicy.ALLOW;
    // Never hand a link to another app.
    const webSchemes = {'https', 'http', 'about', 'data', 'blob'};
    if (!webSchemes.contains(url.scheme)) {
      Logs().w('CalendarIntentPage: blocked ${url.scheme} navigation');
      return NavigationActionPolicy.CANCEL;
    }
    // The service signs in with redirects inside its frame.
    if (!action.isForMainFrame) return NavigationActionPolicy.ALLOW;
    Logs().d('CalendarIntentPage: main-frame navigation to ${url.host}');
    if (_isAllowedTopLevel(url)) return NavigationActionPolicy.ALLOW;
    Logs().w('CalendarIntentPage: blocked main-frame navigation');
    return NavigationActionPolicy.CANCEL;
  }

  /// The wrapper (blank, data or its base URL) and the SSO pages.
  bool _isAllowedTopLevel(Uri url) {
    if (url.scheme == 'about' || url.scheme == 'data') return true;
    if (_OriginOf.web(url) == null) return false;
    final isWrapperBase =
        url.origin == _clientOrigin &&
        (url.path.isEmpty || url.path == '/') &&
        !url.hasQuery;
    return isWrapperBase || _isSsoHost(url);
  }

  /// The SSO issuer host and any host of its registrable domain (last two
  /// labels: good enough for the demo).
  bool _isSsoHost(Uri url) {
    final domain = _ssoDomain;
    if (domain == null || url.scheme != 'https') return false;
    return url.host == domain || url.host.endsWith('.$domain');
  }

  void _onLoadStop(InAppWebViewController controller, WebUri? url) {
    final uri = url?.uriValue;
    if (uri == null || _OriginOf.web(uri) == null) return;
    if (!_isClientOrigin(uri)) _enterSsoPage();
  }

  void _onLoadError(
    InAppWebViewController controller,
    WebResourceRequest request,
    WebResourceError error,
  ) {
    final host = request.url.uriValue.host;
    if (request.isForMainFrame != true) {
      Logs().d('CalendarIntentPage: frame load failed on $host, ${error.type}');
      return;
    }
    // A load replaced by "Sign in" or "Reload".
    if (error.type == WebResourceErrorType.CANCELLED) return;
    Logs().w('CalendarIntentPage: page load failed on $host, ${error.type}');
    _showError('Calendar could not be loaded.');
  }

  void _onHttpError(
    InAppWebViewController controller,
    WebResourceRequest request,
    WebResourceResponse response,
  ) {
    final host = request.url.uriValue.host;
    if (request.isForMainFrame != true) {
      Logs().d(
        'CalendarIntentPage: frame load failed on $host, '
        '${response.statusCode}',
      );
      return;
    }
    Logs().w(
      'CalendarIntentPage: page load failed on $host, ${response.statusCode}',
    );
    _showError('Calendar could not be loaded.');
  }

  @override
  Widget build(BuildContext context) {
    final onSignIn = _ssoOrigin == null ? null : _openSsoSignIn;
    final onReload = _canLoadWrapper ? _reloadWrapper : null;
    final baseUrl = _wrapperBaseUrl;
    final html = _wrapperHtml;
    return Scaffold(
      appBar: AppBar(
        title: const Text('New event'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => _finish(const CalendarIntentCancelled()),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.login),
            tooltip: 'Sign in',
            onPressed: onSignIn,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload',
            onPressed: onReload,
          ),
        ],
      ),
      body: Stack(
        children: [
          InAppWebView(
            initialData: baseUrl == null || html == null
                ? null
                : InAppWebViewInitialData(
                    data: html,
                    baseUrl: baseUrl,
                    historyUrl: baseUrl,
                  ),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              useShouldOverrideUrlLoading: true,
              // Android: the service and the SSO set cookies in a frame.
              thirdPartyCookiesEnabled: true,
              // iOS: use the shared cookie store.
              sharedCookiesEnabled: true,
            ),
            onWebViewCreated: (controller) {
              _controller = controller;
              controller.addJavaScriptHandler(
                handlerName: _handlerName,
                callback: _onJsMessage,
              );
            },
            shouldOverrideUrlLoading: _onNavigation,
            onLoadStop: _onLoadStop,
            onReceivedError: _onLoadError,
            onReceivedHttpError: _onHttpError,
          ),
          if (_error != null)
            _CalendarIntentErrorView(
              message: _error!,
              onClose: () => _finish(CalendarIntentError(_error!)),
              onSignIn: onSignIn,
              onReload: onReload,
            )
          else if (_loading)
            const _CalendarIntentLoadingView(),
        ],
      ),
    );
  }
}

/// Origins as `scheme://host[:port]` strings, null when not a web origin.
abstract final class _OriginOf {
  static String? web(Uri url) {
    if (url.scheme != 'https' && url.scheme != 'http') return null;
    return url.host.isEmpty ? null : url.origin;
  }

  static String? https(String value) {
    final url = Uri.tryParse(value);
    if (url == null || url.scheme != 'https') return null;
    return web(url);
  }

  /// The last two labels of [origin]'s host.
  static String? registrableDomain(String? origin) {
    if (origin == null) return null;
    final labels = Uri.parse(origin).host.split('.');
    return labels.length <= 2
        ? labels.join('.')
        : labels.sublist(labels.length - 2).join('.');
  }
}

/// The page shown at the client origin: frames the service page [href],
/// relays its messages to the Flutter handler and posts the answer back.
class _CalendarIntentWrapper {
  const _CalendarIntentWrapper({required this.href, required this.handlerName});

  final Uri href;
  final String handlerName;

  String get html {
    final src = const HtmlEscape(
      HtmlEscapeMode.attribute,
    ).convert(href.toString());
    final hrefOrigin = _jsString(href.origin);
    final handler = _jsString(handlerName);
    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>html, body { margin: 0; padding: 0; overflow: hidden; } iframe { display: block; }</style>
</head>
<body>
<iframe id="svc" src="$src" allow="clipboard-write" style="border:0;width:100vw;height:100vh"></iframe>
<script>
(() => {
  const HREF_ORIGIN = $hrefOrigin;
  const svc = document.getElementById('svc');
  window.addEventListener('message', e => {
    if (e.source !== svc.contentWindow || e.origin !== HREF_ORIGIN) return;
    if (!window.flutter_inappwebview) return;
    window.flutter_inappwebview.callHandler(
      $handler,
      typeof e.data === 'string' ? e.data : JSON.stringify(e.data)
    );
  });
  window.__calendarAnswer = data => {
    if (svc.contentWindow) svc.contentWindow.postMessage(data, HREF_ORIGIN);
  };
})();
</script>
</body>
</html>
''';
  }

  /// A JS string literal that cannot close the `<script>` element.
  static String _jsString(String value) =>
      jsonEncode(value).replaceAll('<', r'<');
}

class _CalendarIntentLoadingView extends StatelessWidget {
  const _CalendarIntentLoadingView();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Opening Calendar…'),
          ],
        ),
      ),
    );
  }
}

class _CalendarIntentErrorView extends StatelessWidget {
  const _CalendarIntentErrorView({
    required this.message,
    required this.onClose,
    required this.onSignIn,
    required this.onReload,
  });

  final String message;
  final VoidCallback onClose;
  final VoidCallback? onSignIn;
  final VoidCallback? onReload;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: onSignIn,
              icon: const Icon(Icons.login),
              label: const Text('Sign in'),
            ),
            TextButton.icon(
              onPressed: onReload,
              icon: const Icon(Icons.refresh),
              label: const Text('Reload'),
            ),
            TextButton(onPressed: onClose, child: const Text('Close')),
          ],
        ),
      ),
    );
  }
}
