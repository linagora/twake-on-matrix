import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source.provider.dart';
import 'package:twake_chat/domain/tasks/usecases/list_task_destinations_usecase.dart';

part 'list_task_destinations_usecase.provider.g.dart';

@riverpod
ListTaskDestinationsUseCase listTaskDestinationsUseCase(Ref ref) =>
    ListTaskDestinationsUseCase(ref.watch(tasksSourceProvider));
