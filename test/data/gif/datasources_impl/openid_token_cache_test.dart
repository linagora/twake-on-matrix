import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';

void main() {
  late DateTime now;
  late List<Completer<OpenIdCredentials>> asked;
  late OpenIdTokenCache cache;

  OpenIdCredentials credentials(String token, {int expiresIn = 3600}) =>
      OpenIdCredentials(
        accessToken: token,
        tokenType: 'Bearer',
        matrixServerName: 'example.com',
        expiresIn: expiresIn,
      );

  setUp(() {
    now = DateTime(2026, 12, 3, 10);
    asked = [];
    cache = OpenIdTokenCache(
      request: () {
        final completer = Completer<OpenIdCredentials>();
        asked.add(completer);
        return completer.future;
      },
      now: () => now,
    );
  });

  test('asks the homeserver once for callers that wait together', () async {
    final first = cache.token();
    final second = cache.token();
    asked.single.complete(credentials('a'));

    expect((await first).accessToken, 'a');
    expect((await second).accessToken, 'a');
  });

  test('keeps the token until a minute before it expires', () async {
    final first = cache.token();
    asked.single.complete(credentials('a', expiresIn: 600));
    await first;

    now = now.add(const Duration(minutes: 8, seconds: 59));
    expect((await cache.token()).accessToken, 'a');
    expect(asked, hasLength(1));

    now = now.add(const Duration(seconds: 1));
    final renewed = cache.token();
    asked.last.complete(credentials('b'));

    expect((await renewed).accessToken, 'b');
    expect(asked, hasLength(2));
  });

  test('gives up on a homeserver that does not answer', () {
    fakeAsync((async) {
      Object? failure;
      cache.token().catchError((Object error) {
        failure = error;
        return credentials('unused');
      });

      async.elapse(OpenIdTokenCache.requestTimeout);

      expect(failure, isA<TimeoutException>());
      cache.token();
      expect(asked, hasLength(2));
    });
  });

  test('asks again after a failed request', () async {
    final failed = cache.token();
    asked.single.completeError(Exception('offline'));
    await expectLater(failed, throwsException);

    final retried = cache.token();
    asked.last.complete(credentials('b'));

    expect((await retried).accessToken, 'b');
    expect(asked, hasLength(2));
  });

  test('drops the token the proxy refused', () async {
    final first = cache.token();
    asked.single.complete(credentials('a'));
    cache.invalidate(await first);

    final renewed = cache.token();
    asked.last.complete(credentials('b'));

    expect((await renewed).accessToken, 'b');
  });

  test('keeps a newer token when an older one is refused', () async {
    final first = cache.token();
    asked.single.complete(credentials('a'));
    final stale = await first;
    cache.invalidate(stale);
    final newer = cache.token();
    asked.last.complete(credentials('b'));
    await newer;

    cache.invalidate(stale);

    expect((await cache.token()).accessToken, 'b');
    expect(asked, hasLength(2));
  });
}
