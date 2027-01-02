import 'dart:convert';
import 'dart:io';

import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/network/dio_client.dart';
import 'package:twake_chat/data/network/dio_client.provider.dart';
import 'package:twake_chat/data/network/identity_endpoint.dart';
import 'package:twake_chat/data/network/interceptor/authorization_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/authorization_interceptor.provider.dart';
import 'package:twake_chat/data/network/interceptor/dynamic_url_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/dynamic_url_interceptor.provider.dart';
import 'package:twake_chat/data/network/interceptor/matrix_dio_cache_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/matrix_dio_cache_interceptor.provider.dart';
import 'package:twake_chat/data/network/tom_endpoint.dart';
import 'package:twake_chat/data/network/user_info/user_info_api.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';

void main() {
  late HttpServer server;
  late List<HttpRequest> requests;
  late MatrixDioCacheInterceptor cache;
  late DioClient client;
  late AuthorizationInterceptor authorization;
  late DynamicUrlInterceptors tomServer;
  late ProviderContainer container;

  final userInfoPath = TomEndpoint.userInfoServicePath
      .generateTomUserInfoEndpoint('@alice:example.com');
  final videoCallPath = TomEndpoint.videoCallRoomsServicePath
      .generateTomEndpoint();

  setUp(() async {
    requests = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request);
      await utf8.decoder.bind(request).join();
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'request': requests.length}));
      await request.response.close();
    });
    cache = MatrixDioCacheInterceptor(
      options: CacheOptions(
        store: MemCacheStore(),
        policy: CachePolicy.forceCache,
      ),
    );
    authorization = AuthorizationInterceptor()..accessToken = 'token';
    tomServer = DynamicUrlInterceptors()
      ..changeBaseUrl('http://${server.address.host}:${server.port}');
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        tomServerUrlInterceptorProvider.overrideWithValue(tomServer),
        authorizationInterceptorProvider.overrideWithValue(authorization),
        memCacheDioInterceptorProvider.overrideWithValue(cache),
      ],
    );
    client = container.read(tomDioClientProvider);
  });

  tearDown(() => server.close(force: true));

  test('serves a registered user info request from the cache', () async {
    cache.addUriSupportsCache([userInfoPath]);

    final first = await client.get(userInfoPath);
    final second = await client.get(userInfoPath);

    expect(requests, hasLength(1));
    expect(
      requests.single.headers.value(HttpHeaders.authorizationHeader),
      'Bearer token',
    );
    expect(second, first);
  });

  test('caches a user info answer for the token that asked', () async {
    getIt.registerSingleton<MemCacheStore>(MemCacheStore());
    addTearDown(() => getIt.unregister<MemCacheStore>());
    final api = container.read(userInfoApiProvider);

    await api.getUserInfo('@alice:example.com', refresh: true);
    await api.getUserInfo('@alice:example.com');
    expect(requests, hasLength(1));

    authorization.accessToken = 'other';
    await api.getUserInfo('@alice:example.com');
    expect(requests, hasLength(2));

    authorization.accessToken = 'token';
    await api.getUserInfo('@alice:example.com');
    expect(requests, hasLength(2));
  });

  test('a switch while a request leaves never mixes two accounts', () async {
    final address = 'http://${server.address.host}:${server.port}';
    void connect(String account) {
      tomServer.changeBaseUrl('$address/$account');
      authorization.accessToken = account;
    }

    // Dio runs each interceptor in its own turn of the event loop: the switch
    // lands in each of them.
    for (var turn = 0; turn < 8; turn++) {
      connect('a');
      final answer = client.get(userInfoPath);
      for (var i = 0; i < turn; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      connect('b');
      await answer;

      final sent = requests.last;
      expect(
        sent.headers.value(HttpHeaders.authorizationHeader),
        'Bearer ${sent.uri.pathSegments.first}',
        reason: 'switch in turn $turn',
      );
    }
  });

  test('sends every video call room creation to the server', () async {
    cache.addUriSupportsCache([
      userInfoPath,
      '${TomEndpoint.invitationServicePath.generateTomEndpoint()}/id/status',
      IdentityEndpoint.hashDetailsServicePath.generateTwakeIdentityEndpoint(),
    ]);

    await client.postToGetBody(videoCallPath, data: const {});
    await client.postToGetBody(videoCallPath, data: const {});

    expect(requests, hasLength(2));
  });
}
