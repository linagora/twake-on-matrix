import 'dart:async';

import 'package:http/http.dart' as http;

/// Downloads images, once per address however many widgets wait for it.
///
/// The HTTP client lives as long as downloads are running, so that a list of
/// images reuses its connections instead of opening one per image.
class SharedImageDownloads {
  SharedImageDownloads._();

  static final instance = SharedImageDownloads._();

  static const _timeout = Duration(seconds: 30);

  final Map<Uri, _Download> _running = {};
  http.Client? _client;

  /// The caller must [SharedImageDownload.leave] once it stops waiting.
  SharedImageDownload join(Uri uri) {
    final download = _running[uri] ??= _start(uri);
    download.waiting++;
    return SharedImageDownload._(
      download.response,
      onLeave: () {
        if (--download.waiting > 0) return;
        download.abort();
        _forget(uri, download);
      },
    );
  }

  _Download _start(Uri uri) {
    final download = _Download();
    download.response = _get(
      uri,
      download,
    ).whenComplete(() => _forget(uri, download));
    return download;
  }

  void _forget(Uri uri, _Download download) {
    if (!identical(_running[uri], download)) return;
    _running.remove(uri);
    if (_running.isNotEmpty) return;
    _client?.close();
    _client = null;
  }

  // A timeout only stops waiting: the abort closes the stalled connection.
  Future<http.Response> _get(Uri uri, _Download download) async {
    final request = http.AbortableRequest(
      'GET',
      uri,
      abortTrigger: download.abortTrigger.future,
    );
    try {
      return await (_client ??= http.Client())
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } on TimeoutException {
      download.abort();
      rethrow;
    }
  }
}

/// One widget's share in a download.
class SharedImageDownload {
  SharedImageDownload._(this.response, {required void Function() onLeave})
    : _onLeave = onLeave;

  final Future<http.Response> response;
  final void Function() _onLeave;
  bool _left = false;

  /// Aborts the download when nobody else waits for it.
  void leave() {
    if (_left) return;
    _left = true;
    _onLeave();
  }
}

class _Download {
  final abortTrigger = Completer<void>();
  late final Future<http.Response> response;
  int waiting = 0;

  void abort() {
    if (!abortTrigger.isCompleted) abortTrigger.complete();
  }
}
