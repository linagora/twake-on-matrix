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

Future<bool> _platformShouldShowRationale() =>
    Permission.notification.shouldShowRequestRationale;

class NotificationPermissionDatasourceImpl
    implements NotificationPermissionDatasource {
  /// [androidSdkInt] gives null outside Android.
  NotificationPermissionDatasourceImpl({
    Future<int?> Function() androidSdkInt = _platformAndroidSdkInt,
    Future<bool> Function() shouldShowRationale = _platformShouldShowRationale,
  }) : _androidSdkInt = androidSdkInt,
       _shouldShowRationale = shouldShowRationale;

  final Future<int?> Function() _androidSdkInt;
  final Future<bool> Function() _shouldShowRationale;

  ({int? sdkInt})? _androidVersion;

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
    systemCanAsk: status.isDenied ? await systemCanAsk() : true,
  );

  /// Before Android 13 there is no dialog. From Android 13 the app first asks
  /// through flutter_local_notifications, so permission_handler can report a
  /// plain denial after « Don't allow » twice: only the rationale tells that
  /// Android will show no dialog any more.
  @visibleForTesting
  Future<bool> systemCanAsk() async {
    final sdkInt = await _androidSdkIntOnce();
    if (sdkInt == null) return true;
    if (sdkInt < _firstSdkWithRuntimeNotificationPermission) return false;
    return _shouldShowRationale();
  }

  // A failed lookup is not kept: the next call looks up again.
  Future<int?> _androidSdkIntOnce() async =>
      (_androidVersion ??= (sdkInt: await _androidSdkInt())).sdkInt;

  @override
  Future<void> openSystemSettings() async {
    if (!await openAppSettings()) {
      Logs().w('NotificationPermissionDatasource: the settings did not open');
    }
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
