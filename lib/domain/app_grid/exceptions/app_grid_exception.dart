sealed class AppGridException implements Exception {
  const AppGridException(this.cause);

  final Object cause;

  @override
  String toString() => '$runtimeType: $cause';
}

final class GetAppGridApplicationsException extends AppGridException {
  const GetAppGridApplicationsException(super.cause);
}
