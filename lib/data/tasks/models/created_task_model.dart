import 'package:json_annotation/json_annotation.dart';

part 'created_task_model.g.dart';

@JsonSerializable(checked: true, createToJson: false)
class CreatedTaskModel {
  const CreatedTaskModel({
    required this.id,
    required this.key,
    required this.title,
  });

  factory CreatedTaskModel.fromJson(Map<String, dynamic> json) =>
      _$CreatedTaskModelFromJson(json);

  final String id;
  final String key;
  final String title;
}
