import 'package:freezed_annotation/freezed_annotation.dart';

part 'assistant_consent.freezed.dart';

@freezed
abstract class AssistantRequest with _$AssistantRequest {
  const factory AssistantRequest({
    required String assistantId,
    required String requesterId,
    required DateTime at,
  }) = _AssistantRequest;
}

@freezed
abstract class AssistantAnswer with _$AssistantAnswer {
  const factory AssistantAnswer({
    required String assistantId,
    required String userId,
    required bool accepted,
    required DateTime at,
  }) = _AssistantAnswer;
}

@freezed
abstract class AssistantConsent with _$AssistantConsent {
  const factory AssistantConsent({
    @Default(<AssistantRequest>[]) List<AssistantRequest> requests,
    @Default(<AssistantAnswer>[]) List<AssistantAnswer> answers,
  }) = _AssistantConsent;
}
