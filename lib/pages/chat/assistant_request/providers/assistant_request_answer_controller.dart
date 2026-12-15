import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source.provider.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';

part 'assistant_request_answer_controller.g.dart';

@riverpod
class AssistantRequestAnswerController
    extends _$AssistantRequestAnswerController {
  @override
  FutureOr<void> build({
    required String userId,
    required String roomId,
    required AssistantRequest request,
  }) {}

  Future<void> answer({required bool accepted}) async {
    final source = ref.read(assistantConsentSourceProvider);
    final keepSaving = ref.keepAlive();
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => source.saveAnswer(
        userId: userId,
        roomId: roomId,
        assistantId: request.assistantId,
        accepted: accepted,
      ),
    );
    keepSaving.close();
    if (!ref.mounted) return;
    state = result;
  }
}
