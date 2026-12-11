import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_assistant_answer_source.provider.dart';
import 'package:twake_chat/domain/assistant/usecases/send_assistant_answer_usecase.dart';

part 'send_assistant_answer_usecase.provider.g.dart';

@riverpod
SendAssistantAnswerUseCase sendAssistantAnswerUseCase(Ref ref, String userId) =>
    SendAssistantAnswerUseCase(
      ref.watch(assistantAnswerSourceProvider(userId)),
    );
