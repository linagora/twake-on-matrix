import 'package:freezed_annotation/freezed_annotation.dart';

part 'task_destination.freezed.dart';

@freezed
abstract class TaskDestination with _$TaskDestination {
  const factory TaskDestination({
    required String boardId,
    required String name,
    required bool isInbox,
    required bool acceptsTasks,
  }) = _TaskDestination;
}
