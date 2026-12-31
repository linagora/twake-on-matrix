import 'dart:async';

import 'package:http/http.dart' as http;

class ResponseTimeoutHttpClient extends http.BaseClient {
  ResponseTimeoutHttpClient(
    this._inner, {
    this.timeout = const Duration(seconds: 35),
  });

  final http.Client _inner;
  final Duration timeout;

  static final _slowPath = RegExp(
    r'/_matrix/(.+/)?(sync|media(?!(/v3)?/config$)|createRoom|invite|join'
    r'|knock|messages)(/|$)',
  );
  static final _keyDownloadPath = RegExp(r'/_matrix/.+/room_keys/keys(/|$)');

  static bool _isSlow(http.BaseRequest request) =>
      _slowPath.hasMatch(request.url.path) ||
      request.method == 'GET' && _keyDownloadPath.hasMatch(request.url.path);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final response = _inner.send(request);
    if (_isSlow(request)) return response;
    return response.timeout(
      timeout,
      onTimeout: () {
        response.then((late) => late.stream.drain<void>()).ignore();
        throw TimeoutException('No response from the server', timeout);
      },
    );
  }

  @override
  void close() => _inner.close();
}
