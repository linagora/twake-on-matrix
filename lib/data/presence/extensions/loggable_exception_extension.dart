extension LoggableExceptionExtension on Exception {
  Exception get withoutReplyText {
    final exception = this;
    return exception is FormatException
        ? FormatException(exception.message, null, exception.offset)
        : exception;
  }
}
