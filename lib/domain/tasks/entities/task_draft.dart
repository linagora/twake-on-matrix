import 'package:freezed_annotation/freezed_annotation.dart';

part 'task_draft.freezed.dart';

@freezed
abstract class TaskDraft with _$TaskDraft {
  const factory TaskDraft({
    @Default('') String title,
    @Default('') String description,
  }) = _TaskDraft;
}
