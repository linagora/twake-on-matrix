import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:twake_chat/data/notifications/datasources_impl/notification_permission_datasource_impl.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';

void main() {
  test('toNotificationPermission_whenDeniedAndAskable_isDenied', () {
    expect(
      toNotificationPermission(PermissionStatus.denied, canAskAtRuntime: true),
      NotificationPermission.denied,
    );
  });

  test(
    'toNotificationPermission_whenDeniedBeforeAndroid13_isPermanentlyDenied',
    () {
      expect(
        toNotificationPermission(
          PermissionStatus.denied,
          canAskAtRuntime: false,
        ),
        NotificationPermission.permanentlyDenied,
      );
    },
  );

  test('toNotificationPermission_whenGranted_isGrantedAtEverySdk', () {
    for (final canAskAtRuntime in [true, false]) {
      expect(
        toNotificationPermission(
          PermissionStatus.granted,
          canAskAtRuntime: canAskAtRuntime,
        ),
        NotificationPermission.granted,
      );
    }
  });

  test('toNotificationPermission_whenBlocked_isPermanentlyDenied', () {
    for (final status in [
      PermissionStatus.permanentlyDenied,
      PermissionStatus.restricted,
    ]) {
      expect(
        toNotificationPermission(status, canAskAtRuntime: true),
        NotificationPermission.permanentlyDenied,
      );
    }
  });
}
