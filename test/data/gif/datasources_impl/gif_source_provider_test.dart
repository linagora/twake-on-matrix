import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/gif/datasources_impl/gif_source.provider.dart';

import '../../../providers/fake_active_account.dart';
import '../../drive/support/fake_http_adapter.dart';

class _FakeClient extends Fake implements Client {
  _FakeClient(this.userID, this.serverName);

  @override
  final String? userID;
  final String serverName;
  final openIdRequestsFor = <String>[];

  @override
  Future<OpenIdCredentials> requestOpenIdToken(
    String userId,
    Map<String, Object?> body,
  ) async {
    openIdRequestsFor.add(userId);
    return OpenIdCredentials(
      accessToken: 'openid-of-$userId',
      tokenType: 'Bearer',
      matrixServerName: serverName,
      expiresIn: 3600,
    );
  }
}

void main() {
  late FakeHttpAdapter adapter;

  ProviderContainer containerWith({required String proxyUrl}) {
    adapter = FakeHttpAdapter(
      (_) => jsonResponse({
        'modules': {
          'gif': {
            'attribution': {'name': 'KLIPY'},
          },
        },
      }),
    );
    return ProviderContainer.test(
      overrides: [
        ...activeAccountOverridesFollowing(),
        twakeProxyUrlProvider.overrideWithValue(proxyUrl),
        gifProxyDioProvider.overrideWithValue(
          Dio()..httpClientAdapter = adapter,
        ),
      ],
    );
  }

  test('offers no GIFs without a proxy URL', () {
    final container = containerWith(proxyUrl: '');
    container
        .read(fakeActiveAccountProvider.notifier)
        .set(_FakeClient('@alice:a.org', 'a.org'));

    expect(container.read(gifSourceProvider), isNull);
  });

  test('offers no GIFs without an account', () {
    final container = containerWith(proxyUrl: 'https://proxy.example.com');

    expect(container.read(gifSourceProvider), isNull);
  });

  test('asks the proxy with the token of the account now active', () async {
    final container = containerWith(proxyUrl: 'https://proxy.example.com');
    container.listen(gifSourceProvider, (_, _) {});
    final alice = _FakeClient('@alice:a.org', 'a.org');
    final bob = _FakeClient('@bob:b.org', 'b.org');

    container.read(fakeActiveAccountProvider.notifier).set(alice);
    await container.read(gifSourceProvider)!.searchPlaceholder();
    container.read(fakeActiveAccountProvider.notifier).set(bob);
    await container.read(gifSourceProvider)!.searchPlaceholder();

    expect(
      adapter.requests.map(
        (r) => (
          r.headers[HttpHeaders.authorizationHeader],
          r.headers['x-matrix-server-name'],
        ),
      ),
      [
        ('Bearer openid-of-@alice:a.org', 'a.org'),
        ('Bearer openid-of-@bob:b.org', 'b.org'),
      ],
    );
    expect(alice.openIdRequestsFor, ['@alice:a.org']);
    expect(bob.openIdRequestsFor, ['@bob:b.org']);
  });
}
