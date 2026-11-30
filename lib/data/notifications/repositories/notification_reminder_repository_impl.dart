import 'package:twake_chat/data/notifications/datasources/notification_permission_datasource.dart';
import 'package:twake_chat/data/notifications/datasources/notification_reminder_datasource.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/domain/notifications/repositories/notification_reminder_repository.dart';

class NotificationReminderRepositoryImpl
    implements NotificationReminderRepository {
  const NotificationReminderRepositoryImpl(
    this._permissionDatasource,
    this._reminderDatasource,
  );

  final NotificationPermissionDatasource _permissionDatasource;
  final NotificationReminderDatasource _reminderDatasource;

  @override
  Future<NotificationPermission> permission() => _permissionDatasource.status();

  @override
  Future<NotificationPermission> requestPermission() =>
      _permissionDatasource.request();

  @override
  Future<void> openSystemSettings() =>
      _permissionDatasource.openSystemSettings();

  @override
  Future<DateTime?> dismissedAt() => _reminderDatasource.readDismissedAt();

  @override
  Future<void> saveDismissedAt(DateTime time) =>
      _reminderDatasource.writeDismissedAt(time);
}
