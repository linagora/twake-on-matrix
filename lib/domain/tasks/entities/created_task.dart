import 'package:freezed_annotation/freezed_annotation.dart';

part 'created_task.freezed.dart';

@freezed
abstract class CreatedTask with _$CreatedTask {
  const factory CreatedTask({
    required String id,
    required String boardId,
    required String title,
    required Uri url,
    @Default(true) bool isDescribed,
  }) = _CreatedTask;
}
