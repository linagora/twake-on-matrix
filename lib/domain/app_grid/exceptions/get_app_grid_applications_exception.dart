class GetAppGridApplicationsException implements Exception {
  const GetAppGridApplicationsException(this.cause);

  final Object cause;

  @override
  String toString() => '$runtimeType: $cause';
}
