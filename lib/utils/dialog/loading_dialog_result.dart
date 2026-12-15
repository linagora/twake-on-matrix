class LoadingDialogResult<T> {
  const LoadingDialogResult({this.result, this.error, this.stackTrace});

  final T? result;
  final dynamic error;
  final StackTrace? stackTrace;
}
