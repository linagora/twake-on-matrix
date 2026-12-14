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
  var counter = 0;
  Map<Object?, Object?>? tray;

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
    if (client.getRoomById(_roomId) == null) {
      client.rooms.add(
        Room(id: _roomId, client: client, membership: Membership.join),
      );
    }
  });

  setUp(() {
    shown.clear();
    onFirstShow = null;
    tray = null;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'show') {
            shown.add(Map<Object?, Object?>.from(call.arguments as Map));
            final deliver = onFirstShow;
            onFirstShow = null;
            if (deliver != null) unawaited(deliver());
          }
          if (call.method == 'getActiveNotificationMessagingStyle') {
            return tray;
          }
          if (call.method == 'initialize') return true;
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

    test('when the room key comes after the push, the generic notification '
        'is quiet and the one that replaces it is silent', () async {
      final (:sessionId, :sessionKey, :content) = encrypt(_silent);
      onFirstShow = () async {
        await receiveKey(sessionId, sessionKey);
        await Future.delayed(const Duration(milliseconds: 50));
        client.onSync.add(SyncUpdate(nextBatch: 'key'));
      };

      await push(
        eventId: '\$late${counter++}',
        type: EventTypes.Encrypted,
        content: content,
      );

      expect(shown, hasLength(2));
      expect(specifics(shown.first), containsPair('silent', true));
      expect(specifics(shown.last), containsPair('silent', true));
    });

    test('when the room key comes after the push, an ordinary message is '
        'quiet first, then rings once decrypted', () async {
      final (:sessionId, :sessionKey, :content) = encrypt(_plain);
      onFirstShow = () async {
        await receiveKey(sessionId, sessionKey);
        await Future.delayed(const Duration(milliseconds: 50));
        client.onSync.add(SyncUpdate(nextBatch: 'key'));
      };

      await push(
        eventId: '\$lateplain${counter++}',
        type: EventTypes.Encrypted,
        content: content,
      );

      expect(shown, hasLength(2));
      expect(specifics(shown.first), containsPair('silent', true));
      expect(specifics(shown.last), containsPair('silent', false));
      expect(shown.last['body'], 'hello');
    });

    test('when the room key never comes, the generic notification rings '
        'after the wait', () async {
      final (:sessionId, :sessionKey, :content) = encrypt(_plain);

      await push(
        eventId: '\$nokey${counter++}',
        type: EventTypes.Encrypted,
        content: content,
      );

      expect(shown, hasLength(2));
      expect(specifics(shown.first), containsPair('silent', true));
      expect(specifics(shown.last), containsPair('silent', false));
    });
  });

  group('on Android with the notification tray', () {
    setUp(() => PlatformInfos.isTestingForAndroid = true);
    tearDown(() => PlatformInfos.isTestingForAndroid = false);

    Future<void> pushLateKey({required bool dismissGeneric}) async {
      final (:sessionId, :sessionKey, :content) = encrypt(_plain);
      onFirstShow = () async {
        final style =
            specifics(shown.first)['styleInformation']!
                as Map<Object?, Object?>;
        tray = dismissGeneric ? null : Map<Object?, Object?>.from(style);
        await receiveKey(sessionId, sessionKey);
        await Future.delayed(const Duration(milliseconds: 50));
        client.onSync.add(SyncUpdate(nextBatch: 'key'));
      };

      await push(
        eventId: '\$tray${counter++}',
        type: EventTypes.Encrypted,
        content: content,
      );
    }

    test('the generic notification still in the tray is replaced by the '
        'decrypted message', () async {
      await pushLateKey(dismissGeneric: false);

      expect(shown, hasLength(2));
      expect(shown.last['body'], 'hello');
      expect(specifics(shown.last), containsPair('silent', false));
    });

    test('the decrypted message is shown when the user dismissed the quiet '
        'generic notification before the room key came', () async {
      await pushLateKey(dismissGeneric: true);

      expect(shown, hasLength(2));
      expect(shown.last['body'], 'hello');
      expect(specifics(shown.last), containsPair('silent', false));
    });
  });

  group('in the app on iOS', () {
    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      FlutterLocalNotificationsPlatform.instance =
          IOSFlutterLocalNotificationsPlugin();
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      FlutterLocalNotificationsPlatform.instance =
          AndroidFlutterLocalNotificationsPlugin();
    });

    test('a message plays a sound, a silent one does not', () async {
      await push(eventId: '\$ios${counter++}', content: _plain);
      await push(eventId: '\$ios${counter++}', content: _silent);

      expect(specifics(shown.first), containsPair('presentSound', true));
      expect(specifics(shown.last), containsPair('presentSound', false));
    });

    test('an encrypted message waiting for its room key plays no sound, then '
        'plays it once decrypted unless it is silent', () async {
      for (final (content, rings) in [(_plain, true), (_silent, false)]) {
        shown.clear();
        final (:sessionId, :sessionKey, content: encrypted) = encrypt(content);
        onFirstShow = () async {
          await receiveKey(sessionId, sessionKey);
          await Future.delayed(const Duration(milliseconds: 50));
          client.onSync.add(SyncUpdate(nextBatch: 'key'));
        };

        await push(
          eventId: '\$iosLate${counter++}',
          type: EventTypes.Encrypted,
          content: encrypted,
        );

        expect(shown, hasLength(2));
        expect(specifics(shown.first), containsPair('presentSound', false));
        expect(specifics(shown.last), containsPair('presentSound', rings));
      }
    });
  });
}
