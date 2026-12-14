import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/usecases/answer_assistant_request_usecase.provider.dart';

part 'assistant_request_answer_provider.g.dart';

@riverpod
class AssistantRequestAnswer extends _$AssistantRequestAnswer {
  @override
  FutureOr<void> build({required String userId, required String roomId}) {}

  Future<void> answer(
    AssistantRequest request, {
    required bool accepted,
  }) async {
    final useCase = ref.read(answerAssistantRequestUseCaseProvider);
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => useCase.execute(
        userId: userId,
        roomId: roomId,
        request: request,
        accepted: accepted,
      ),
    );
    if (!ref.mounted) return;
    state = result;
  }
}
