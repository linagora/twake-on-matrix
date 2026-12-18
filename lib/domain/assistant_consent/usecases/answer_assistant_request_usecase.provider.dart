import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant_consent/datasources_impl/assistant_consent_source.provider.dart';
import 'package:twake_chat/domain/assistant_consent/usecases/answer_assistant_request_usecase.dart';

part 'answer_assistant_request_usecase.provider.g.dart';

@riverpod
AnswerAssistantRequestUseCase answerAssistantRequestUseCase(Ref ref) =>
    AnswerAssistantRequestUseCase(ref.watch(assistantConsentSourceProvider));
