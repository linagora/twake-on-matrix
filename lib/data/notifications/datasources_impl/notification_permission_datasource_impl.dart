import 'package:permission_handler/permission_handler.dart';
import 'package:twake_chat/data/notifications/datasources/notification_permission_datasource.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/utils/platform_infos.dart';

class NotificationPermissionDatasourceImpl
    implements NotificationPermissionDatasource {
  const NotificationPermissionDatasourceImpl();

  @override
  Future<NotificationPermission> status() async {
    // Only the mobile apps ask the system before showing a notification.
    if (!PlatformInfos.isMobile) return NotificationPermission.granted;
    return _toPermission(await Permission.notification.status);
  }

  @override
  Future<NotificationPermission> request() async {
    if (!PlatformInfos.isMobile) return NotificationPermission.granted;
    return _toPermission(await Permission.notification.request());
  }

  @override
  Future<void> openSystemSettings() => openAppSettings();

  NotificationPermission _toPermission(PermissionStatus status) =>
      switch (status) {
        PermissionStatus.granted ||
        PermissionStatus.limited ||
        PermissionStatus.provisional => NotificationPermission.granted,
        PermissionStatus.denied => NotificationPermission.denied,
        PermissionStatus.permanentlyDenied ||
        PermissionStatus.restricted => NotificationPermission.permanentlyDenied,
      };
}
