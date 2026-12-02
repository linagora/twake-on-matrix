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

  group('systemCanAsk', () {
    Future<NotificationPermission> deniedOn(
      int? sdkInt, {
      bool rationale = true,
    }) async => toNotificationPermission(
      PermissionStatus.denied,
      systemCanAsk: await NotificationPermissionDatasourceImpl(
        androidSdkInt: () async => sdkInt,
        shouldShowRationale: () async => rationale,
      ).systemCanAsk(),
    );

    test('systemCanAsk_onAndroid12L_opensTheSettings', () async {
      expect(await deniedOn(32), NotificationPermission.permanentlyDenied);
    });

    test('systemCanAsk_onAndroid13WithARationale_asksAgain', () async {
      expect(
        await deniedOn(33, rationale: true),
        NotificationPermission.denied,
      );
    });

    test(
      'systemCanAsk_onAndroid13WithoutARationale_opensTheSettings',
      () async {
        expect(
          await deniedOn(33, rationale: false),
          NotificationPermission.permanentlyDenied,
        );
      },
    );

    test('systemCanAsk_outsideAndroid_asksAgain', () async {
      expect(
        await deniedOn(null, rationale: false),
        NotificationPermission.denied,
      );
    });

    test('systemCanAsk_afterAFailedLookup_looksUpAgain', () async {
      var calls = 0;
      final datasource = NotificationPermissionDatasourceImpl(
        androidSdkInt: () async {
          calls++;
          if (calls == 1) throw Exception('device info unavailable');
          return 32;
        },
        shouldShowRationale: () async => true,
      );

      await expectLater(datasource.systemCanAsk(), throwsException);
      expect(await datasource.systemCanAsk(), isFalse);
      expect(await datasource.systemCanAsk(), isFalse);
      expect(calls, 2);
    });
  });
}
