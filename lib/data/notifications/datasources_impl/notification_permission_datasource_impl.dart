import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:twake_chat/data/notifications/datasources/notification_permission_datasource.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/utils/platform_infos.dart';

const _firstSdkWithRuntimeNotificationPermission = 33;

Future<int?> _platformAndroidSdkInt() async => PlatformInfos.isAndroid
    ? (await DeviceInfoPlugin().androidInfo).version.sdkInt
    : null;

class NotificationPermissionDatasourceImpl
    implements NotificationPermissionDatasource {
  /// [androidSdkInt] gives null outside Android.
  NotificationPermissionDatasourceImpl({
    Future<int?> Function() androidSdkInt = _platformAndroidSdkInt,
  }) : _androidSdkInt = androidSdkInt;

  final Future<int?> Function() _androidSdkInt;

  bool? _canAskAtRuntime;

  @override
  Future<NotificationPermission> status() async {
    // Only the mobile apps ask the system before showing a notification.
    if (!PlatformInfos.isMobile) return NotificationPermission.granted;
    return _withDialogCheck(await Permission.notification.status);
  }

  @override
  Future<NotificationPermission> request() async {
    if (!PlatformInfos.isMobile) return NotificationPermission.granted;
    return _withDialogCheck(await Permission.notification.request());
  }

  Future<NotificationPermission> _withDialogCheck(
    PermissionStatus status,
  ) async => toNotificationPermission(
    status,
    systemCanAsk: status.isDenied ? await _systemCanAsk() : true,
  );

  // The app first asks through flutter_local_notifications, so
  // permission_handler can report a plain denial after « Don't allow » twice;
  // only the rationale tells that Android will show no dialog any more.
  Future<bool> _systemCanAsk() async {
    if (!await canAskAtRuntime()) return false;
    if (!PlatformInfos.isAndroid) return true;
    return Permission.notification.shouldShowRequestRationale;
  }

  @override
  Future<void> openSystemSettings() async {
    if (!await openAppSettings()) {
      Logs().w('NotificationPermissionDatasource: the settings did not open');
    }
  }

  // Before Android 13 there is no dialog. A failed lookup is not kept.
  @visibleForTesting
  Future<bool> canAskAtRuntime() async {
    if (_canAskAtRuntime case final cached?) return cached;
    final sdkInt = await _androidSdkInt();
    return _canAskAtRuntime =
        sdkInt == null || sdkInt >= _firstSdkWithRuntimeNotificationPermission;
  }
}

/// A denial the system shows no dialog for can only be undone in the settings.
@visibleForTesting
NotificationPermission toNotificationPermission(
  PermissionStatus status, {
  required bool systemCanAsk,
}) => switch (status) {
  PermissionStatus.granted ||
  PermissionStatus.limited ||
  PermissionStatus.provisional => NotificationPermission.granted,
  PermissionStatus.denied =>
    systemCanAsk
        ? NotificationPermission.denied
        : NotificationPermission.permanentlyDenied,
  PermissionStatus.permanentlyDenied ||
  PermissionStatus.restricted => NotificationPermission.permanentlyDenied,
};
