import 'package:json_annotation/json_annotation.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';

part 'task_board_model.g.dart';

@JsonSerializable(checked: true, createToJson: false)
class TaskBoardModel {
  const TaskBoardModel({
    required this.id,
    required this.sections,
    required this.tasks,
  });

  factory TaskBoardModel.fromJson(Map<String, dynamic> json) =>
      _$TaskBoardModelFromJson(json);

  final String id;
  final List<TaskSectionModel> sections;
  final List<TaskModel> tasks;

  TaskBoard toEntity() => TaskBoard(
    id: id,
    sections: [
      for (final section in sections)
        TaskSection(
          id: section.id,
          name: section.name,
          isUnstarted: section.category == 'unstarted',
        ),
    ],
    tasksByKey: {for (final task in tasks) task.key: task.toEntity()},
  );
}

@JsonSerializable(checked: true, createToJson: false)
class TaskSectionModel {
  const TaskSectionModel({required this.id, required this.name, this.category});

  factory TaskSectionModel.fromJson(Map<String, dynamic> json) =>
      _$TaskSectionModelFromJson(json);

  final String id;
  final String name;
  final String? category;
}

@JsonSerializable(checked: true, createToJson: false)
class TaskModel {
  const TaskModel({
    required this.key,
    required this.title,
    required this.assignees,
    this.sectionId,
    this.dueDate,
    this.completedAt,
  });

  factory TaskModel.fromJson(Map<String, dynamic> json) =>
      _$TaskModelFromJson(json);

  final String key;
  final String title;
  final List<TaskPersonModel> assignees;
  final String? sectionId;
  final String? dueDate;
  final String? completedAt;

  TaskSummary toEntity() => TaskSummary(
    key: key,
    title: title,
    isDone: completedAt != null,
    assignees: [for (final person in assignees) ?person.displayName],
    sectionId: sectionId,
    dueDate: DateTime.tryParse(dueDate ?? ''),
  );
}

@JsonSerializable(checked: true, createToJson: false)
class TaskPersonModel {
  const TaskPersonModel({this.name, this.email});

  factory TaskPersonModel.fromJson(Map<String, dynamic> json) =>
      _$TaskPersonModelFromJson(json);

  final String? name;
  final String? email;

  String? get displayName => name ?? email;
}
