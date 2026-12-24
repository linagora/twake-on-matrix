import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source.provider.dart';
import 'package:twake_chat/domain/tasks/usecases/create_task_usecase.dart';

part 'create_task_usecase.provider.g.dart';

@riverpod
CreateTaskUseCase createTaskUseCase(Ref ref) =>
    CreateTaskUseCase(ref.watch(tasksSourceProvider));
