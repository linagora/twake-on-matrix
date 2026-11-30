import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:twake_chat/data/notifications/datasources_impl/notification_permission_datasource_impl.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';

void main() {
  test('toNotificationPermission_whenDeniedAndTheSystemCanAsk_isDenied', () {
    expect(
      toNotificationPermission(PermissionStatus.denied, systemCanAsk: true),
      NotificationPermission.denied,
    );
  });

  test(
    'toNotificationPermission_whenDeniedWithNoDialogLeft_isPermanentlyDenied',
    () {
      expect(
        toNotificationPermission(PermissionStatus.denied, systemCanAsk: false),
        NotificationPermission.permanentlyDenied,
      );
    },
  );

  test('toNotificationPermission_whenGranted_isGrantedEitherWay', () {
    for (final systemCanAsk in [true, false]) {
      expect(
        toNotificationPermission(
          PermissionStatus.granted,
          systemCanAsk: systemCanAsk,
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
        toNotificationPermission(status, systemCanAsk: true),
        NotificationPermission.permanentlyDenied,
      );
    }
  });

  group('canAskAtRuntime', () {
    Future<bool> canAskOn(int? sdkInt) => NotificationPermissionDatasourceImpl(
      androidSdkInt: () async => sdkInt,
    ).canAskAtRuntime();

    test('canAskAtRuntime_onAndroid12L_isFalse', () async {
      expect(await canAskOn(32), isFalse);
    });

    test('canAskAtRuntime_onAndroid13_isTrue', () async {
      expect(await canAskOn(33), isTrue);
    });

    test('canAskAtRuntime_outsideAndroid_isTrue', () async {
      expect(await canAskOn(null), isTrue);
    });

    test('canAskAtRuntime_afterAFailedLookup_looksUpAgain', () async {
      var calls = 0;
      final datasource = NotificationPermissionDatasourceImpl(
        androidSdkInt: () async {
          calls++;
          if (calls == 1) throw Exception('device info unavailable');
          return 32;
        },
      );

      await expectLater(datasource.canAskAtRuntime(), throwsException);
      expect(await datasource.canAskAtRuntime(), isFalse);
      expect(await datasource.canAskAtRuntime(), isFalse);
      expect(calls, 2);
    });
  });
}
