import 'package:matrix/matrix.dart';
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
  Future<NotificationPermission> permission() =>
      _logged('permission', _permissionDatasource.status);

  @override
  Future<NotificationPermission> requestPermission() =>
      _logged('requestPermission', _permissionDatasource.request);

  @override
  Future<void> openSystemSettings() =>
      _logged('openSystemSettings', _permissionDatasource.openSystemSettings);

  @override
  Future<DateTime?> dismissedAt() =>
      _logged('dismissedAt', _reminderDatasource.readDismissedAt);

  @override
  Future<void> saveDismissedAt(DateTime time) => _logged(
    'saveDismissedAt',
    () => _reminderDatasource.writeDismissedAt(time),
  );

  Future<T> _logged<T>(String what, Future<T> Function() run) async {
    try {
      return await run();
    } catch (error, stackTrace) {
      Logs().w('NotificationReminderRepository::$what', error, stackTrace);
      rethrow;
    }
  }
}
