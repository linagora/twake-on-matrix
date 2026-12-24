import 'package:freezed_annotation/freezed_annotation.dart';

part 'task_board.freezed.dart';

@freezed
abstract class TaskBoard with _$TaskBoard {
  const TaskBoard._();

  const factory TaskBoard({
    required String id,
    required List<TaskSection> sections,
    required Map<String, TaskSummary> tasksByKey,
  }) = _TaskBoard;

  TaskSection? get defaultSection =>
      sections.where((section) => section.isUnstarted).firstOrNull ??
      sections.firstOrNull;

  String? sectionNameOf(TaskSummary task) => sections
      .where((section) => section.id == task.sectionId)
      .firstOrNull
      ?.name;
}

@freezed
abstract class TaskSection with _$TaskSection {
  const factory TaskSection({
    required String id,
    required String name,
    @Default(false) bool isUnstarted,
  }) = _TaskSection;
}

@freezed
abstract class TaskSummary with _$TaskSummary {
  const factory TaskSummary({
    required String key,
    required String title,
    required bool isDone,
    required List<String> assignees,
    String? sectionId,
    DateTime? dueDate,
  }) = _TaskSummary;
}
