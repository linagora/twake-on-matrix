sealed class TasksException implements Exception {
  const TasksException();
}

final class TasksSignedOut extends TasksException {
  const TasksSignedOut();
}

final class TasksRequestFailed extends TasksException {
  const TasksRequestFailed();
}
