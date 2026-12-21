import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:twake_chat/utils/response_timeout_http_client.dart';

void main() {
  const timeout = Duration(seconds: 35);
  const api = 'https://server/_matrix/client/v3';

  Object? outcomeAfter(
    Duration wait,
    String url, {
    Duration answersAfter = const Duration(days: 1),
  }) => fakeAsync((async) {
    final client = ResponseTimeoutHttpClient(
      MockClient(
        (_) => Future.delayed(answersAfter, () => http.Response('{}', 200)),
      ),
    );
    Object? outcome;
    client
        .post(Uri.parse(url))
        .then<void>(
          (response) => outcome = response.statusCode,
          onError: (Object e) => outcome = e,
        );
    async.elapse(wait);
    return outcome;
  });

  test('fails a request the server never answers', () {
    const url = '$api/rooms/!room/leave';

    expect(outcomeAfter(timeout - const Duration(seconds: 1), url), isNull);
    expect(outcomeAfter(timeout, url), isA<TimeoutException>());
  });

  test('gives the answer that comes in time', () {
    expect(
      outcomeAfter(timeout, '$api/logout', answersAfter: timeout ~/ 2),
      200,
    );
  });

  test('ignores an answer that comes after the timeout', () {
    expect(
      outcomeAfter(timeout * 3, '$api/logout', answersAfter: timeout * 2),
      isA<TimeoutException>(),
    );
  });

  for (final path in [
    '$api/sync?timeout=30000',
    '$api/createRoom',
    '$api/rooms/!room/invite',
    '$api/rooms/!room/join',
    '$api/join/!room',
    '$api/knock/!room',
    '$api/rooms/!room/messages?dir=b',
    'https://server/_matrix/media/v3/upload?filename=a.mp4',
    'https://server/_matrix/client/v1/media/download/remote/id',
  ]) {
    test('waits as long as it takes for $path', () {
      expect(outcomeAfter(timeout * 10, path), isNull);
      expect(outcomeAfter(timeout * 10, path, answersAfter: timeout * 5), 200);
    });
  }

  test('limits the media config, read before each upload', () {
    expect(
      outcomeAfter(timeout, 'https://server/_matrix/client/v1/media/config'),
      isA<TimeoutException>(),
    );
  });
}
