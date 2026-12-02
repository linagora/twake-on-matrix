abstract class NotificationReminderDatasource {
  Future<DateTime?> readDismissedAt();

  Future<void> writeDismissedAt(DateTime time);
}
