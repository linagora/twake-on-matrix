import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/assistant_consent/policy/assistant_request_waiting_policy.dart';

part 'assistant_request_waiting_policy.provider.g.dart';

@riverpod
AssistantRequestWaitingPolicy assistantRequestWaitingPolicy(Ref ref) =>
    const AssistantRequestWaitingPolicy();
