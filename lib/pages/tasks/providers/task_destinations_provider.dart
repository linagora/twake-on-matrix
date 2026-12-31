import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/tasks/entities/task_destination.dart';
import 'package:twake_chat/domain/tasks/usecases/list_task_destinations_usecase.provider.dart';

part 'task_destinations_provider.g.dart';

@riverpod
Future<List<TaskDestination>> taskDestinations(Ref ref) =>
    ref.watch(listTaskDestinationsUseCaseProvider).execute();
