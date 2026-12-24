import 'package:freezed_annotation/freezed_annotation.dart';

part 'task_link.freezed.dart';

@freezed
abstract class TaskLink with _$TaskLink {
  const factory TaskLink({
    required String boardId,
    required String taskKey,
    required Uri url,
  }) = _TaskLink;
}
