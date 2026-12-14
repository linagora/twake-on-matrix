import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
// ignore: depend_on_referenced_packages
import 'package:vodozemac/vodozemac.dart' as vod;
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/push_helper.dart';

import '../fake_client.dart';

const _roomId = '!726s6s6q:example.com';
const _senderKey = 'aliceCurve25519SenderKey';

const _plain = <String, Object?>{'msgtype': 'm.text', 'body': 'hello'};
const _silent = <String, Object?>{..._plain, 'app.twake.chat.silent': true};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final shown = <Map<Object?, Object?>>[];
  late Client client;
  Future<void> Function()? onFirstShow;
  var initializeDelay = Duration.zero;
  int? failingShow;
  var dismissed = false;
  var counter = 0;

  setUpAll(() async {
    sqfliteFfiInit();
    client = await getClient(
      database: await MatrixSdkDatabase.init(
        'push_helper_silent_message_test',
        database: await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    // The fake server has no sync filter route for this user.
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
    shown.clear();
    onFirstShow = null;
    initializeDelay = Duration.zero;
    failingShow = null;
    dismissed = false;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'show') {
            shown.add(Map<Object?, Object?>.from(call.arguments as Map));
            final deliver = onFirstShow;
            onFirstShow = null;
            if (deliver != null) unawaited(deliver());
            if (shown.length == failingShow) {
              throw PlatformException(code: 'show');
            }
          }
          if (call.method == 'getActiveNotifications') {
            return dismissed
                ? <Object?>[]
                : [
                    for (final n in shown) {'id': n['id']},
                  ];
          }
          if (call.method == 'initialize') {
            await Future.delayed(initializeDelay);
            return true;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Map<Object?, Object?> specifics(Map<Object?, Object?> notification) =>
      notification['platformSpecifics']! as Map<Object?, Object?>;

  Future<void> push({
    required String eventId,
    String type = EventTypes.Message,
    Map<String, Object?>? content,
  }) => pushHelper(
    PushNotification.fromJson({
      'devices': [],
      'event_id': eventId,
      'room_id': _roomId,
      'sender': '@alice:example.com',
      'type': type,
      'content': ?content,
      'counts': {'unread': 1},
    }),
    client: client,
    l10n: lookupL10n(const Locale('en')),
  );

  ({String sessionId, String sessionKey, Map<String, Object?> content}) encrypt(
    Map<String, Object?> content,
  ) {
    final session = vod.GroupSession();
    final sessionKey = session.sessionKey;
    return (
      sessionId: session.sessionId,
      sessionKey: sessionKey,
      content: {
        'algorithm': AlgorithmTypes.megolmV1AesSha2,
        'ciphertext': session.encrypt(
          jsonEncode({
            'type': EventTypes.Message,
            'content': content,
            'room_id': _roomId,
          }),
        ),
        'device_id': 'ALICEDEVICE',
        'sender_key': _senderKey,
        'session_id': session.sessionId,
      },
    );
  }

  Future<void> receiveKey(String sessionId, String sessionKey) => client
      .encryption!
      .keyManager
      .setInboundGroupSession(_roomId, sessionId, _senderKey, {
        'algorithm': AlgorithmTypes.megolmV1AesSha2,
        'room_id': _roomId,
        'session_id': sessionId,
        'session_key': sessionKey,
      });

  Future<void> pushWithLateKey(
    Map<String, Object?> clear, {
    void Function()? beforeKey,
  }) {
    final (:sessionId, :sessionKey, :content) = encrypt(clear);
    onFirstShow = () async {
      beforeKey?.call();
      await receiveKey(sessionId, sessionKey);
      await Future.delayed(const Duration(milliseconds: 50));
      client.onSync.add(SyncUpdate(nextBatch: 'key'));
    };
    return push(
      eventId: '\$late${counter++}',
      type: EventTypes.Encrypted,
      content: content,
    );
  }

  group('on Android', () {
    test('a message notifies with sound and vibration', () async {
      await push(eventId: '\$plain${counter++}', content: _plain);

      expect(specifics(shown.single), containsPair('silent', false));
      expect(specifics(shown.single), containsPair('playSound', true));
    });

    test('a silent message notifies without sound or vibration, and leaves '
        'the sound of the channel alone', () async {
      await push(eventId: '\$silent${counter++}', content: _silent);

      expect(shown.single['body'], 'hello');
      expect(specifics(shown.single), containsPair('silent', true));
      expect(specifics(shown.single), containsPair('playSound', true));
      expect(specifics(shown.single), containsPair('enableVibration', true));
    });

    test('a silent mention notifies without sound', () async {
      await push(
        eventId: '\$mention${counter++}',
        content: {
          ..._silent,
          'm.mentions': {
            'user_ids': [client.userID],
          },
        },
      );

      expect(specifics(shown.single), containsPair('silent', true));
    });

    for (final value in <Object?>[
      'true',
      1,
      false,
      null,
      <String, Object?>{},
    ]) {
      test('a key set to ${jsonEncode(value)} does not silence', () async {
        await push(
          eventId: '\$untrusted${counter++}',
          content: {..._plain, 'app.twake.chat.silent': value},
        );

        expect(specifics(shown.single), containsPair('silent', false));
      });
    }

    test('a silent message fetched from the server after the push notifies '
        'without sound', () async {
      const eventId = r'$fetched';
      FakeMatrixApi
              .currentApi!
              .api['GET']!['/client/v3/rooms/${Uri.encodeComponent(_roomId)}/event/${Uri.encodeComponent(eventId)}'] =
          (_) => {
            'type': EventTypes.Message,
            'content': _silent,
            'event_id': eventId,
            'room_id': _roomId,
            'sender': '@alice:example.com',
            'origin_server_ts': 1,
          };

      await pushHelper(
        PushNotification.fromJson({
          'devices': [],
          'event_id': eventId,
          'room_id': _roomId,
          'counts': {'unread': 1},
        }),
        client: client,
        l10n: lookupL10n(const Locale('en')),
      );

      expect(shown.single['body'], 'hello');
      expect(specifics(shown.single), containsPair('silent', true));
    });

    test('a silent encrypted message notifies without sound', () async {
      final (:sessionId, :sessionKey, :content) = encrypt(_silent);
      await receiveKey(sessionId, sessionKey);

      await push(
        eventId: '\$encrypted${counter++}',
        type: EventTypes.Encrypted,
        content: content,
      );

      expect(shown.single['body'], 'hello');
      expect(specifics(shown.single), containsPair('silent', true));
    });

    test('when the room key comes after the push, neither the generic '
        'notification nor the one that replaces it makes a sound', () async {
      await pushWithLateKey(_silent);

      expect(shown, hasLength(2));
      expect(specifics(shown.first), containsPair('silent', true));
      expect(specifics(shown.last), containsPair('silent', true));
    });

    test('when the room key comes after the push, a message alerts once it '
        'is decrypted', () async {
      await pushWithLateKey(_plain);

      expect(shown, hasLength(2));
      expect(specifics(shown.first), containsPair('silent', true));
      expect(shown.last['body'], 'hello');
      expect(specifics(shown.last), containsPair('silent', false));
      expect(specifics(shown.last), containsPair('onlyAlertOnce', false));
    });

    test('a paused app keeps syncing until the room key comes', () async {
      final previous = pushRoomKeyTimeout;
      pushRoomKeyTimeout = const Duration(seconds: 2);
      addTearDown(() => pushRoomKeyTimeout = previous);
      final (:sessionId, :sessionKey, :content) = encrypt(_silent);
      onFirstShow = () async {
        await Future.delayed(const Duration(milliseconds: 300));
        await receiveKey(sessionId, sessionKey);
      };

      await push(
        eventId: '\$synced${counter++}',
        type: EventTypes.Encrypted,
        content: content,
      );

      expect(shown, hasLength(2));
      expect(shown.last['body'], 'hello');
      expect(specifics(shown.last), containsPair('silent', true));
    });

    test(
      'the wait for the room key counts from the arrival of the push',
      () async {
        final previous = pushRoomKeyTimeout;
        pushRoomKeyTimeout = const Duration(milliseconds: 400);
        addTearDown(() => pushRoomKeyTimeout = previous);
        initializeDelay = const Duration(milliseconds: 300);
        final (sessionId: _, sessionKey: _, :content) = encrypt(_plain);
        final elapsed = Stopwatch()..start();

        await push(
          eventId: '\$slowpush${counter++}',
          type: EventTypes.Encrypted,
          content: content,
        );

        expect(shown, hasLength(2));
        expect(specifics(shown.last), containsPair('silent', false));
        expect(elapsed.elapsed, lessThan(const Duration(milliseconds: 600)));
      },
    );

    test(
      'when the decrypted notification fails, the generic one alerts',
      () async {
        failingShow = 2;

        await pushWithLateKey(_plain);

        expect(shown, hasLength(3));
        expect(shown.last['body'], shown.first['body']);
        expect(specifics(shown.last), containsPair('silent', false));
      },
    );

    test('when the room key never comes, the generic notification alerts '
        'once the wait is over', () async {
      final previous = pushRoomKeyTimeout;
      pushRoomKeyTimeout = const Duration(milliseconds: 200);
      addTearDown(() => pushRoomKeyTimeout = previous);
      final (sessionId: _, sessionKey: _, :content) = encrypt(_plain);

      await push(
        eventId: '\$undecryptable${counter++}',
        type: EventTypes.Encrypted,
        content: content,
      );

      expect(shown, hasLength(2));
      expect(specifics(shown.first), containsPair('silent', true));
      expect(shown.last['body'], shown.first['body']);
      expect(specifics(shown.last), containsPair('silent', false));
    });
  });

  group('in the app on iOS', () {
    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      PlatformInfos.isTestingForIOS = true;
      FlutterLocalNotificationsPlatform.instance =
          IOSFlutterLocalNotificationsPlugin();
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      PlatformInfos.isTestingForIOS = false;
      FlutterLocalNotificationsPlatform.instance =
          AndroidFlutterLocalNotificationsPlugin();
    });

    test('a message plays a sound, a silent one does not', () async {
      await push(eventId: '\$ios${counter++}', content: _plain);
      await push(eventId: '\$ios${counter++}', content: _silent);

      expect(specifics(shown.first), containsPair('presentSound', true));
      expect(specifics(shown.last), containsPair('presentSound', false));
    });

    test('when the room key comes after the push, a message plays a sound '
        'once it is decrypted', () async {
      await pushWithLateKey(_plain);

      expect(shown, hasLength(2));
      expect(specifics(shown.first), containsPair('presentSound', false));
      expect(shown.last['body'], 'hello');
      expect(specifics(shown.last), containsPair('presentSound', true));
    });

    test('a notification dismissed while the room key is awaited is not '
        'shown again', () async {
      await pushWithLateKey(_plain, beforeKey: () => dismissed = true);

      expect(shown, hasLength(1));
      expect(specifics(shown.single), containsPair('presentSound', false));
    });
  });
}
