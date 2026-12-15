import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source.provider.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/policy/assistant_request_waiting_policy.provider.dart';

part 'waiting_assistant_request_provider.g.dart';

@riverpod
Stream<AssistantRequest?> waitingAssistantRequest(
  Ref ref, {
  required String userId,
  required String roomId,
}) async* {
  final policy = ref.watch(assistantRequestWaitingPolicyProvider);
  final source = ref.watch(assistantConsentSourceProvider);
  await source.loadStoredConsent(userId: userId, roomId: roomId);
  if (!ref.mounted) return;
  yield* source
      .watchConsent(userId: userId, roomId: roomId)
      .map((consent) => policy.requestsWaitingFor(consent, userId).firstOrNull);
}
