import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source.provider.dart';
import 'package:twake_chat/domain/tasks/usecases/read_task_board_usecase.dart';

part 'read_task_board_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
ReadTaskBoardUseCase readTaskBoardUseCase(Ref ref) =>
    ReadTaskBoardUseCase(ref.watch(tasksSourceProvider));
