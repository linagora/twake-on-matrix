import 'package:json_annotation/json_annotation.dart';
import 'package:twake_chat/domain/tasks/entities/task_destination.dart';

part 'task_destination_model.g.dart';

@JsonSerializable(checked: true, createToJson: false)
class TaskDestinationsModel {
  const TaskDestinationsModel({required this.boards});

  factory TaskDestinationsModel.fromJson(Map<String, dynamic> json) =>
      _$TaskDestinationsModelFromJson(json);

  final List<TaskDestinationModel> boards;
}

@JsonSerializable(checked: true, createToJson: false)
class TaskDestinationModel {
  const TaskDestinationModel({
    required this.id,
    required this.name,
    required this.role,
    this.inbox = false,
    this.archived = false,
  });

  factory TaskDestinationModel.fromJson(Map<String, dynamic> json) =>
      _$TaskDestinationModelFromJson(json);

  static const _readOnlyRole = 'viewer';

  final String id;
  final String name;
  final String role;
  final bool inbox;
  final bool archived;

  TaskDestination toEntity() => TaskDestination(
    boardId: id,
    name: name,
    isInbox: inbox,
    acceptsTasks: role != _readOnlyRole && !archived,
  );
}
