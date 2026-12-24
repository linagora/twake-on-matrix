sealed class TasksException implements Exception {
  const TasksException();
}

final class TasksSignedOut extends TasksException {
  const TasksSignedOut();
}

final class TasksAccessDenied extends TasksException {
  const TasksAccessDenied();
}

final class TasksRequestFailed extends TasksException {
  const TasksRequestFailed();
}

final class TaskMayExist extends TasksException {
  const TaskMayExist();
}
