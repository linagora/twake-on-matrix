import 'package:twake_chat/domain/tasks/entities/task_destination.dart';
import 'package:twake_chat/domain/tasks/sources/tasks_source.dart';

class ListTaskDestinationsUseCase {
  const ListTaskDestinationsUseCase(this._source);

  final TasksSource _source;

  Future<List<TaskDestination>> execute() async {
    final open = [
      for (final destination in await _source.listDestinations())
        if (destination.acceptsTasks) destination,
    ];
    return [
      ...open.where((destination) => destination.isInbox),
      ...open.where((destination) => !destination.isInbox),
    ];
  }
}
