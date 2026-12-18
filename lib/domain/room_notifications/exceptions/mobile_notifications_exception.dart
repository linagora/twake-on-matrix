sealed class MobileNotificationsException implements Exception {
  const MobileNotificationsException(this.message, {this.cause});

  final String message;
  final Object? cause;
}

class MobileNotificationsSaveFailedException
    extends MobileNotificationsException {
  const MobileNotificationsSaveFailedException({required Object super.cause})
    : super('Failed to save the mobile notifications of the room');
}
