// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:twake_chat/main.dart';
import 'package:twake_chat/utils/background_push.dart';
import 'package:vodozemac/vodozemac.dart' as vod;

Future<void> _sendLifecycle(AppLifecycleState state) =>
    ServicesBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/lifecycle',
      const StringCodec().encodeMessage(state.toString()),
      (_) {},
    );

const _notificationsChannel = MethodChannel(
  'dexterous.com/flutter/local_notifications',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BackgroundPush.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_notificationsChannel, (call) async {
          return call.method == 'initialize' ? true : null;
        });
  });

  tearDown(() {
    BackgroundPush.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_notificationsChannel, null);
  });

  test('a resume while the rooms still load starts the GUI once', () async {
    sqfliteFfiInit();
    if (!vod.isInitialized()) {
      await vod.init(libraryPath: './vodozemac/debug/');
    }
    final client = Client(
      'serve_background_fetch_test',
      httpClient: FakeMatrixApi(),
      database: await MatrixSdkDatabase.init(
        'serve_background_fetch_test',
        database: await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    addTearDown(client.dispose);
    await client.checkHomeserver(
      Uri.parse('https://fakeServer.notExisting'),
      checkWellKnown: false,
    );
    await client.init(
      newToken: 'abcd',
      newUserID: '@test:fakeServer.notExisting',
      newHomeserver: client.homeserver,
      newDeviceName: 'Test Client',
      newDeviceID: 'GHTYAJCE',
      waitForFirstSync: false,
    );
    // The rooms are still read from the database.
    final rooms = Completer<void>();
    client.roomsLoading = rooms.future;
    var guiStarts = 0;
    await _sendLifecycle(AppLifecycleState.detached);

    final serving = serveBackgroundFetch(
      [client],
      client,
      () async => guiStarts++,
    );
    await _sendLifecycle(AppLifecycleState.resumed);
    rooms.complete();
    await serving;
    await pumpEventQueue();

    expect(guiStarts, 1);
  });
}
