import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.dart';
import 'package:twake_chat/domain/assistant_consent/policy/assistant_request_waiting_policy.provider.dart';

part 'room_assistant_consent_reader.provider.g.dart';

@riverpod
RoomAssistantConsentReader roomAssistantConsentReader(Ref ref) =>
    RoomAssistantConsentReader(
      policy: ref.watch(assistantRequestWaitingPolicyProvider),
    );
