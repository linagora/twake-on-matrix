import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/push_helper.dart';

import '../fake_client.dart';

const _roomId = '!726s6s6q:example.com';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  late Client client;
  String? showErrorCode;
  var showCalls = 0;
  var counter = 0;

  setUpAll(() async {
    sqfliteFfiInit();
    client = await getClient(
      database: await MatrixSdkDatabase.init(
        'push_helper_show_refused_test',
        database: await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    ((client.httpClient as TimeoutHttpClient).inner as FakeMatrixApi)
            .api['POST']!['/client/v3/user/${Uri.encodeComponent(client.userID!)}/filter'] =
        (_) => {'filter_id': 'push'};
    client.backgroundSync = false;
    await client.oneShotSync();
    if (client.getRoomById(_roomId) == null) {
      client.rooms.add(
        Room(id: _roomId, client: client, membership: Membership.join),
      );
    }
  });

  setUp(() {
    showErrorCode = null;
    showCalls = 0;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'show') {
            showCalls++;
            final code = showErrorCode;
            if (code != null) throw PlatformException(code: code);
          }
          if (call.method == 'initialize') return true;
          if (call.method == 'getActiveNotifications') return [];
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> push({required bool fetchFails}) {
    final eventId = '\$refused${counter++}';
    if (!fetchFails) {
      FakeMatrixApi
              .currentApi!
              .api['GET']!['/client/v3/rooms/${Uri.encodeComponent(_roomId)}/event/${Uri.encodeComponent(eventId)}'] =
          (_) => {
            'type': EventTypes.Message,
            'content': {'msgtype': 'm.text', 'body': 'hello'},
            'event_id': eventId,
            'room_id': _roomId,
            'sender': '@alice:example.com',
            'origin_server_ts': 1,
          };
    }
    return pushHelper(
      PushNotification.fromJson({
        'devices': [],
        'event_id': eventId,
        'room_id': _roomId,
        'sender': '@alice:example.com',
        'type': EventTypes.Message,
        if (!fetchFails) 'content': {'msgtype': 'm.text', 'body': 'hello'},
        'counts': {'unread': 1},
      }),
      client: client,
      l10n: lookupL10n(const Locale('en')),
    );
  }

  for (final fetchFails in [false, true]) {
    final path = fetchFails ? 'fallback' : 'normal';

    test('iOS refusing to show the $path notification with Error 2003 does '
        'not make the push crash', () async {
      showErrorCode = 'Error 2003';

      await push(fetchFails: fetchFails);

      expect(showCalls, greaterThan(0));
    });

    test('another failure of the $path notification still surfaces', () async {
      showErrorCode = 'Error 100';

      await expectLater(
        push(fetchFails: fetchFails),
        throwsA(isA<PlatformException>()),
      );
    });
  }
}
