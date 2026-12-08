import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/side_service_assistant_source.dart';
import 'package:twake_chat/data/assistant/datasources_impl/side_service_locator.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'assistant_source.provider.g.dart';

@Riverpod(keepAlive: true)
Dio assistantDio(Ref ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  ref.onDispose(dio.close);
  return dio;
}

@riverpod
AssistantSource? assistantSource(Ref ref, String userId) {
  final client = ref.watch(
    accountClientsProvider.select(
      (clients) =>
          clients.firstWhereOrNull((client) => client.userID == userId),
    ),
  );
  if (client == null) return null;
  final locator = SideServiceLocator(client.httpClient);
  return SideServiceAssistantSource(
    dio: ref.watch(assistantDioProvider),
    serviceUrl: () =>
        locator.locate(userId: userId, homeserver: client.homeserver),
    tokens: OpenIdTokenCache(
      request: () => client.requestOpenIdToken(userId, {}),
    ),
  );
}

@riverpod
Future<String?> myAssistantUserId(Ref ref, String userId) async {
  final assistantId = await ref
      .watch(assistantSourceProvider(userId))
      ?.myAssistantUserId();
  if (assistantId != null && ref.mounted) ref.keepAlive();
  return assistantId;
}
