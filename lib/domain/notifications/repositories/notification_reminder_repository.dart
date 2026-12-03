import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';

abstract class NotificationReminderRepository {
  Future<NotificationPermission> permission();

  Future<NotificationPermission> requestPermission();

  Future<void> openSystemSettings();

  Future<DateTime?> dismissedAt();

  Future<void> saveDismissedAt(DateTime time);
}
