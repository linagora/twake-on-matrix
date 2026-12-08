sealed class PrivateReceiptsException implements Exception {
  const PrivateReceiptsException();
}

final class PrivateReceiptsSaveFailed extends PrivateReceiptsException {
  const PrivateReceiptsSaveFailed();
}
