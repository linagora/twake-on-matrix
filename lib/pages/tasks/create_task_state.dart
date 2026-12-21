import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';

part 'create_task_state.freezed.dart';

@freezed
sealed class CreateTaskState with _$CreateTaskState {
  const factory CreateTaskState.editing({TasksException? failure}) =
      CreateTaskEditing;

  const factory CreateTaskState.connecting() = CreateTaskConnecting;

  const factory CreateTaskState.submitting() = CreateTaskSubmitting;
}
