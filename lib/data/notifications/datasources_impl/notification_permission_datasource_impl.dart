import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:twake_chat/data/notifications/datasources/notification_permission_datasource.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/utils/platform_infos.dart';

const _firstSdkWithRuntimeNotificationPermission = 33;

class NotificationPermissionDatasourceImpl
    implements NotificationPermissionDatasource {
  NotificationPermissionDatasourceImpl({DeviceInfoPlugin? deviceInfo})
    : _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  final DeviceInfoPlugin _deviceInfo;

  late final Future<bool> _canAskAtRuntime = _computeCanAskAtRuntime();

  @override
  Future<NotificationPermission> status() async {
    // Only the mobile apps ask the system before showing a notification.
    if (!PlatformInfos.isMobile) return NotificationPermission.granted;
    return toNotificationPermission(
      await Permission.notification.status,
      canAskAtRuntime: await _canAskAtRuntime,
    );
  }

  @override
  Future<NotificationPermission> request() async {
    if (!PlatformInfos.isMobile) return NotificationPermission.granted;
    return toNotificationPermission(
      await Permission.notification.request(),
      canAskAtRuntime: await _canAskAtRuntime,
    );
  }

  @override
  Future<void> openSystemSettings() => openAppSettings();

  Future<bool> _computeCanAskAtRuntime() async {
    if (!PlatformInfos.isAndroid) return true;
    final sdkInt = (await _deviceInfo.androidInfo).version.sdkInt;
    return sdkInt >= _firstSdkWithRuntimeNotificationPermission;
  }
}

/// Before Android 13 notifications are only turned off in the settings, with
/// no dialog to ask: a denial there can only be undone in the settings.
@visibleForTesting
NotificationPermission toNotificationPermission(
  PermissionStatus status, {
  required bool canAskAtRuntime,
}) => switch (status) {
  PermissionStatus.granted ||
  PermissionStatus.limited ||
  PermissionStatus.provisional => NotificationPermission.granted,
  PermissionStatus.denied =>
    canAskAtRuntime
        ? NotificationPermission.denied
        : NotificationPermission.permanentlyDenied,
  PermissionStatus.permanentlyDenied ||
  PermissionStatus.restricted => NotificationPermission.permanentlyDenied,
};
