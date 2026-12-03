sealed class SavedMessagesException implements Exception {
  const SavedMessagesException(this.message, {this.cause});

  final String message;
  final Object? cause;
}

class SavedMessagesNoAccountException extends SavedMessagesException {
  const SavedMessagesNoAccountException() : super('No account to save for');
}

class SaveMessageFailedException extends SavedMessagesException {
  const SaveMessageFailedException({required Object super.cause})
    : super('Failed to save the saved messages');
}
