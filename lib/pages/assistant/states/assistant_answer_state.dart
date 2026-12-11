import 'package:freezed_annotation/freezed_annotation.dart';

part 'assistant_answer_state.freezed.dart';

@freezed
sealed class AssistantAnswerState with _$AssistantAnswerState {
  const factory AssistantAnswerState.ready() = AssistantAnswerReady;

  const factory AssistantAnswerState.sending() = AssistantAnswerSending;

  const factory AssistantAnswerState.failed({required String text}) =
      AssistantAnswerFailed;
}
