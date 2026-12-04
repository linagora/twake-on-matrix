import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/data/gif/datasources_impl/twake_proxy_gif_source.dart';
import 'package:twake_chat/domain/gif/sources/gif_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'gif_source.provider.g.dart';

@Riverpod(keepAlive: true)
String twakeProxyUrl(Ref ref) => AppConfig.twakeProxyUrl;

@Riverpod(keepAlive: true)
Dio gifProxyDio(Ref ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
  ref.onDispose(dio.close);
  return dio;
}

@Riverpod(keepAlive: true)
GifSource? gifSource(Ref ref) {
  final baseUrl = Uri.tryParse(ref.watch(twakeProxyUrlProvider));
  final client = ref.watch(activeMatrixClientProvider);
  if (baseUrl == null || !baseUrl.hasAuthority) return null;
  final userId = client?.userID;
  if (client == null || userId == null) return null;
  return TwakeProxyGifSource(
    dio: ref.watch(gifProxyDioProvider),
    baseUrl: baseUrl,
    tokens: OpenIdTokenCache(
      request: () => client.requestOpenIdToken(userId, {}),
    ),
  );
}
