import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/call_ring_notification.dart';

final _ring = CallRing(
  eventId: r'$ring',
  room: const CallRoom('!dm:hs.test'),
  senderId: '@alice:hs.test',
  isVideo: true,
  expiresAt: DateTime.fromMillisecondsSinceEpoch(61000),
  callerName: 'Alice',
  roomName: 'Alice',
  avatarUrl: Uri.parse('mxc://hs.test/alice'),
  isDirect: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = lookupL10n(const Locale('en'));

  group('payload', () {
    test('ringOf_ofItsOwnPayload_givesTheRingAndItsAccount', () {
      // Act
      final notified = CallRingNotification.ringOf(
        CallRingNotification.payloadOf(_ring, receiverId: '@bob:hs.test'),
      );

      // Assert
      expect(notified?.ring, _ring);
      expect(notified?.receiverId, '@bob:hs.test');
    });

    test('ringOf_withoutTheOptionalNames_givesTheRing', () {
      // Arrange
      final bare = CallRing(
        eventId: r'$ring',
        room: const CallRoom('!group:hs.test'),
        senderId: '@alice:hs.test',
        isVideo: false,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(61000),
      );

      // Act
      final notified = CallRingNotification.ringOf(
        CallRingNotification.payloadOf(bare, receiverId: '@bob:hs.test'),
      );

      // Assert
      expect(notified?.ring, bare);
    });

    test('payloadOf_namesTheRoomAndTheAccount_forAPlainNotificationTap', () {
      // Act
      final json = jsonDecode(
        CallRingNotification.payloadOf(_ring, receiverId: '@bob:hs.test'),
      );

      // Assert
      expect(json, containsPair('room_id', '!dm:hs.test'));
      expect(json, containsPair('receiver_id', '@bob:hs.test'));
    });

    for (final (name, payload) in [
      ('no payload', null),
      ('not JSON', 'room'),
      ('a message notification', '{"room_id":"!r","receiver_id":"@b:hs"}'),
      (
        'a ring without its expiry',
        '{"room_id":"!r","receiver_id":"@b:hs","call_ring":'
            r'{"event_id":"$r","sender_id":"@a:hs","is_video":false,'
            '"is_direct":true}}',
      ),
    ]) {
      test('ringOf_${name.replaceAll(' ', '_')}_isNull', () {
        expect(CallRingNotification.ringOf(payload), isNull);
      });
    }
  });

  group('detailsOf', () {
    AndroidNotificationDetails details() => CallRingNotification.detailsOf(
      _ring,
      l10n,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    ).android!;

    test('ringsFullScreenAsACall', () {
      // Act
      final android = details();

      // Assert
      expect(android.fullScreenIntent, isTrue);
      expect(android.category, AndroidNotificationCategory.call);
      expect(android.importance, Importance.max);
      expect(android.channelId, CallRingNotification.channelId);
    });

    test('ringsTheRingtoneInALoopUntilTheRingLapses', () {
      // Act
      final android = details();

      // Assert
      expect(
        android.audioAttributesUsage,
        AudioAttributesUsage.notificationRingtone,
      );
      expect(android.additionalFlags, [4]);
      expect(android.timeoutAfter, 60000);
      expect(android.ongoing, isTrue);
    });

    test('offersDeclineInTheBackgroundAndAnswerInTheApp', () {
      // Act
      final actions = details().actions!;

      // Assert
      expect(actions.map((action) => action.id), [
        CallRingNotification.declineAction,
        CallRingNotification.answerAction,
      ]);
      expect(actions.first.showsUserInterface, isFalse);
      expect(actions.last.showsUserInterface, isTrue);
    });
  });

  test('idOf_isTheSameForTheSameRing_andDiffersForAnother', () {
    // Act
    final id = CallRingNotification.idOf(r'$ring');

    // Assert
    expect(id, CallRingNotification.idOf(r'$ring'));
    expect(id, isNot(CallRingNotification.idOf(r'$other')));
    expect(id, isNonNegative);
  });

  group('isOffScreen', () {
    for (final state in [
      AppLifecycleState.resumed,
      AppLifecycleState.inactive,
    ]) {
      test('anAppOnScreen_${state.name}_ringsItself', () {
        // Act + Assert
        expect(CallRingNotification.isOffScreen(state), isFalse);
      });
    }

    for (final state in [
      null,
      AppLifecycleState.detached,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      test('anAppNotOnScreen_${state?.name ?? 'notStarted'}_rings', () {
        // Act + Assert
        expect(CallRingNotification.isOffScreen(state), isTrue);
      });
    }
  });

  group('show', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    late List<Map<Object?, Object?>> shown;

    setUp(() {
      shown = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'show') {
              shown.add(call.arguments as Map<Object?, Object?>);
            }
            return null;
          });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    Future<bool> show(CallRing ring) => CallRingNotification.show(
      FlutterLocalNotificationsPlugin(),
      ring,
      receiverId: '@bob:hs.test',
      l10n: l10n,
    );

    test('aRingThatLapsedBeforeItIsShown_isNotPosted', () async {
      // Arrange
      final lapsed = _ring.copyWith(
        expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
      );

      // Act
      final posted = await show(lapsed);

      // Assert
      expect(posted, isFalse);
      expect(shown, isEmpty);
    });

    test('aRingStillRinging_isPostedUntilItLapses', () async {
      // Arrange
      final ringing = _ring.copyWith(
        expiresAt: DateTime.now().add(const Duration(seconds: 30)),
      );

      // Act
      final posted = await show(ringing);

      // Assert
      expect(posted, isTrue);
      final android = shown.single['platformSpecifics']! as Map;
      expect(android['timeoutAfter'], inInclusiveRange(29000, 30000));
    });
  });

  group('ringsFromPush', () {
    test('aPushOfAClosedApp_rings', () {
      // Act + Assert
      expect(
        CallRingNotification.ringsFromPush(
          isBackgroundMessage: true,
          lifecycle: AppLifecycleState.resumed,
        ),
        isTrue,
      );
    });

    for (final (lifecycle, rings) in [
      (null, true),
      (AppLifecycleState.detached, true),
      (AppLifecycleState.paused, true),
      (AppLifecycleState.hidden, true),
      (AppLifecycleState.inactive, false),
      (AppLifecycleState.resumed, false),
    ]) {
      test('anAppThatIs_${lifecycle?.name ?? 'notStarted'}_rings_$rings', () {
        // Act + Assert
        expect(
          CallRingNotification.ringsFromPush(
            isBackgroundMessage: false,
            lifecycle: lifecycle,
          ),
          rings,
        );
      });
    }
  });

  group('full-screen prompt', () {
    Future<SharedPreferences> prefs(Map<String, Object> values) {
      SharedPreferences.setMockInitialValues(values);
      return SharedPreferences.getInstance();
    }

    Future<bool> shouldAsk(
      SharedPreferences store, {
      bool canUseFullScreen = false,
      bool isRinging = false,
    }) => CallRingNotification.shouldAskForFullScreen(
      store,
      canUseFullScreen: () async => canUseFullScreen,
      isRinging: () => isRinging,
    );

    test('noRingFromAPushYet_doesNotAsk', () async {
      // Act + Assert
      expect(await shouldAsk(await prefs({})), isFalse);
    });

    test('aRingFromAPush_withoutTheFullScreen_asksOnce', () async {
      // Arrange
      final store = await prefs({});
      await CallRingNotification.markNotified(store);

      // Act
      final first = await shouldAsk(store);
      final second = await shouldAsk(store);

      // Assert
      expect(first, isTrue);
      expect(second, isFalse);
    });

    test('whileACallRings_waitsForALaterResume', () async {
      // Arrange
      final store = await prefs({});
      await CallRingNotification.markNotified(store);

      // Act
      final whileRinging = await shouldAsk(store, isRinging: true);
      final later = await shouldAsk(store);

      // Assert
      expect(whileRinging, isFalse);
      expect(later, isTrue);
    });

    test('aRingFromAPush_withTheFullScreenAllowed_doesNotAsk', () async {
      // Arrange
      final store = await prefs({});
      await CallRingNotification.markNotified(store);

      // Act + Assert
      expect(await shouldAsk(store, canUseFullScreen: true), isFalse);
    });
  });
}
