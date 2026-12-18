import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

/// Demo only: the workplace Calendar app of the signed-in user, full screen.
///
/// The address follows `CALENDAR_SPA_URL` of the Contacts deployment:
/// `https://{localpart}-calendar.{workplace domain}/`. The localpart is the
/// Matrix one and the domain comes from `--dart-define=CALENDAR_DOMAIN`
/// (default `twake.linagora.com`). The Calendar signs in through the SSO in
/// this WebView, so the first open asks for the SSO password.
class CalendarViewPage extends StatefulWidget {
  const CalendarViewPage({super.key, required this.url});

  final Uri url;

  static const _domain = String.fromEnvironment(
    'CALENDAR_DOMAIN',
    defaultValue: 'twake.linagora.com',
  );

  /// Opens the Calendar of the active account, or says why it cannot.
  static Future<void> open(BuildContext context, WidgetRef ref) async {
    final userId = ref.read(activeMatrixClientProvider)?.userID;
    final localpart = userId?.substring(1).split(':').first;
    if (localpart == null || localpart.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No signed-in account')));
      return;
    }
    final url = Uri.https('$localpart-calendar.$_domain', '/');
    Logs().i('CalendarViewPage: opening ${url.host}');
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => CalendarViewPage(url: url)));
  }

  @override
  State<CalendarViewPage> createState() => _CalendarViewPageState();
}

class _CalendarViewPageState extends State<CalendarViewPage> {
  InAppWebViewController? _controller;
  double _progress = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload',
            onPressed: () => _controller?.reload(),
          ),
        ],
        bottom: _progress < 1
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(value: _progress),
              )
            : null,
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri.uri(widget.url)),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          sharedCookiesEnabled: true,
          thirdPartyCookiesEnabled: true,
          useShouldOverrideUrlLoading: true,
        ),
        onWebViewCreated: (controller) => _controller = controller,
        onProgressChanged: (_, progress) =>
            setState(() => _progress = progress / 100),
        shouldOverrideUrlLoading: (_, action) async {
          final url = action.request.url;
          final scheme = url?.scheme ?? '';
          if (action.isForMainFrame) {
            Logs().d('CalendarViewPage: navigating to ${url?.host}');
          }
          return scheme == 'http' || scheme == 'https' || scheme == 'about'
              ? NavigationActionPolicy.ALLOW
              : NavigationActionPolicy.CANCEL;
        },
        onReceivedError: (_, request, error) {
          if (request.isForMainFrame ?? false) {
            Logs().w(
              'CalendarViewPage: ${request.url.host} failed, '
              '${error.type}',
            );
          }
        },
        onReceivedHttpError: (_, request, response) {
          if (request.isForMainFrame ?? false) {
            Logs().w(
              'CalendarViewPage: ${request.url.host} answered '
              '${response.statusCode}',
            );
          }
        },
      ),
    );
  }
}
