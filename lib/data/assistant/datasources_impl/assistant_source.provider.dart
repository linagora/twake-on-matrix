import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/side_service_assistant_source.dart';
import 'package:twake_chat/data/assistant/models/side_service_url.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_well_known_extension.dart';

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
  final client = ref
      .watch(accountClientsProvider)
      .firstWhereOrNull((client) => client.userID == userId);
  if (client == null) return null;
  return SideServiceAssistantSource(
    dio: ref.watch(assistantDioProvider),
    serviceUrl: () async => sideServiceUrlOf(
      (await client.getWellKnownOrFallback())?.additionalProperties,
    ),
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
