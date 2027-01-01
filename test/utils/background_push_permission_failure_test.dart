import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/background_push.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../domain/usecase/room/send_text_message_interactor_test.mocks.dart';
import '../fake_client.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.clientOrNull);

  @override
  final Client? clientOrNull;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const notifications = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  const fcm = MethodChannel('fcm_shared_isolate');

  tearDown(() {
    PlatformInfos.isTestingForAndroid = false;
    messenger
      ..setMockMethodCallHandler(notifications, null)
      ..setMockMethodCallHandler(fcm, null);
  });

  test('the push token is still read when Android cannot ask for the '
      'notification permission', () async {
    final asked = <String>[];
    final push = BackgroundPush(
      _FakeMatrixState(MockClient()),
      Client('push-permission', database: MockDatabase()),
    );
    PlatformInfos.isTestingForAndroid = true;
    FlutterLocalNotificationsPlatform.instance =
        AndroidFlutterLocalNotificationsPlugin();
    messenger
      ..setMockMethodCallHandler(notifications, (call) async {
        asked.add(call.method);
        throw PlatformException(code: 'error', message: 'null context');
      })
      ..setMockMethodCallHandler(fcm, (call) async {
        asked.add(call.method);
        return 'token';
      });

    await push.setupPushGateway();

    expect(asked, ['requestNotificationsPermission', 'getToken']);
  });
}
