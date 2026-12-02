import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/domain/notifications/repositories/notification_reminder_repository.dart';

class FakeNotificationReminderRepository
    implements NotificationReminderRepository {
  FakeNotificationReminderRepository({
    this.currentPermission = NotificationPermission.denied,
    this.permissionAfterRequest = NotificationPermission.granted,
    this.storedDismissedAt,
  });

  NotificationPermission currentPermission;
  NotificationPermission permissionAfterRequest;
  DateTime? storedDismissedAt;
  int requestCalls = 0;
  int openSettingsCalls = 0;

  @override
  Future<NotificationPermission> permission() async => currentPermission;

  @override
  Future<NotificationPermission> requestPermission() async {
    requestCalls++;
    return currentPermission = permissionAfterRequest;
  }

  @override
  Future<void> openSystemSettings() async => openSettingsCalls++;

  @override
  Future<DateTime?> dismissedAt() async => storedDismissedAt;

  @override
  Future<void> saveDismissedAt(DateTime time) async => storedDismissedAt = time;
}

class FailingNotificationReminderRepository
    implements NotificationReminderRepository {
  @override
  Future<NotificationPermission> permission() => _fail();

  @override
  Future<NotificationPermission> requestPermission() => _fail();

  @override
  Future<void> openSystemSettings() => _fail();

  @override
  Future<DateTime?> dismissedAt() => _fail();

  @override
  Future<void> saveDismissedAt(DateTime time) => _fail();

  Future<T> _fail<T>() => Future.error(Exception('storage unavailable'));
}
