import 'dart:async';

import 'package:http/http.dart' as http;

class ResponseTimeoutHttpClient extends http.BaseClient {
  ResponseTimeoutHttpClient(
    this._inner, {
    this.timeout = const Duration(seconds: 35),
  });

  final http.Client _inner;
  final Duration timeout;

  static const _slowPathSegments = {
    'sync',
    'media',
    'createRoom',
    'invite',
    'join',
    'knock',
    'messages',
  };

  static bool _mayBeSlow(Uri url) =>
      url.pathSegments.any(_slowPathSegments.contains) &&
      url.pathSegments.last != 'config';

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final response = _inner.send(request);
    if (_mayBeSlow(request.url)) return response;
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
