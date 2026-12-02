import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';

abstract class NotificationPermissionDatasource {
  Future<NotificationPermission> status();

  Future<NotificationPermission> request();

  Future<void> openSystemSettings();
}
