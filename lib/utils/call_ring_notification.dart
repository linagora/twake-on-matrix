import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/data/datasource_impl/call/matrix_rtc_datasource_impl.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_ring.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/extensions/call_ring_extension.dart';
import 'package:twake_chat/utils/client_manager.dart';

typedef NotifiedCallRing = ({CallRing ring, String receiverId});

/// A call that rings on Android while the app is in the background or closed:
/// a full-screen notification that rings until the ring lapses (DECISION.md
/// D41).
abstract final class CallRingNotification {
  static const channelId = 'incoming_calls';
  static const answerAction = 'call_answer';
  static const declineAction = 'call_decline';
  static const _ringKey = 'call_ring';

  // Notification.FLAG_INSISTENT: the ringtone loops.
  static const _insistent = 4;

  /// On screen, inactive included, the app rings the call itself. A push that
  /// starts a closed app runs before it has any lifecycle state.
  static bool isOffScreen(AppLifecycleState? state) =>
      state != AppLifecycleState.resumed && state != AppLifecycleState.inactive;

  /// A closed app started by a push rings it; an app on screen rings it
  /// itself.
  static bool ringsFromPush({
    required bool isBackgroundMessage,
    required AppLifecycleState? lifecycle,
  }) => isBackgroundMessage || isOffScreen(lifecycle);

  /// A call rang this device from a push: Android 14 may have shown it
  /// without the full screen.
  static Future<void> markNotified(SharedPreferences store) =>
      store.setBool(SettingKeys.callRingNotified, true);

  /// Once, after a call rang from a push, while Android does not allow the
  /// full screen, and not over a ring. Asking counts as asked.
  static Future<bool> shouldAskForFullScreen(
    SharedPreferences store, {
    required Future<bool> Function() canUseFullScreen,
    required bool Function() isRinging,
  }) async {
    if (store.getBool(SettingKeys.callRingNotified) != true) return false;
    if (store.getBool(SettingKeys.callFullScreenAsked) == true) return false;
    if (await canUseFullScreen()) return false;
    if (isRinging()) return false;
    await store.setBool(SettingKeys.callFullScreenAsked, true);
    return true;
  }

  /// Stable from one isolate to another, unlike [String.hashCode].
  static int idOf(String ringId) {
    var hash = 0x811c9dc5;
    for (final unit in ringId.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  static String payloadOf(CallRing ring, {required String receiverId}) =>
      jsonEncode({
        'room_id': ring.room.id,
        'receiver_id': receiverId,
        _ringKey: {
          'event_id': ring.eventId,
          'sender_id': ring.senderId,
          'is_video': ring.isVideo,
          'expires_at': ring.expiresAt.millisecondsSinceEpoch,
          'caller_name': ?ring.callerName,
          'room_name': ?ring.roomName,
          'avatar_url': ?ring.avatarUrl?.toString(),
          'is_direct': ring.isDirect,
        },
      });

  /// The ring a call notification was shown for, null for any other payload.
  static NotifiedCallRing? ringOf(String? payload) {
    final Object? json;
    try {
      json = jsonDecode(payload ?? '');
    } on FormatException {
      return null;
    }
    if (json case {
      'room_id': final String roomId,
      'receiver_id': final String receiverId,
      _ringKey:
          {
            'event_id': final String eventId,
            'sender_id': final String senderId,
            'is_video': final bool isVideo,
            'expires_at': final int expiresAt,
            'is_direct': final bool isDirect,
          } &&
          final Map<String, Object?> fields,
    }) {
      String? text(String key) => switch (fields[key]) {
        final String value => value,
        _ => null,
      };
      final avatarUrl = text('avatar_url');
      return (
        receiverId: receiverId,
        ring: CallRing(
          eventId: eventId,
          room: CallRoom(roomId),
          senderId: senderId,
          isVideo: isVideo,
          expiresAt: DateTime.fromMillisecondsSinceEpoch(expiresAt),
          callerName: text('caller_name'),
          roomName: text('room_name'),
          avatarUrl: avatarUrl == null ? null : Uri.tryParse(avatarUrl),
          isDirect: isDirect,
        ),
      );
    }
    return null;
  }

  static NotificationDetails detailsOf(
    CallRing ring,
    L10n l10n, {
    required DateTime now,
  }) => NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      l10n.callRingChannelName,
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.call,
      fullScreenIntent: true,
      ongoing: true,
      autoCancel: false,
      sound: const RawResourceAndroidNotificationSound('call_ring'),
      audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
      additionalFlags: Int32List.fromList([_insistent]),
      timeoutAfter: ring.expiresAt.difference(now).inMilliseconds,
      actions: [
        AndroidNotificationAction(declineAction, l10n.callDecline),
        AndroidNotificationAction(
          answerAction,
          l10n.callAnswer,
          showsUserInterface: true,
        ),
      ],
    ),
  );

  /// Whether it posted: not once the ring lapsed, as Android cancels only
  /// after a positive timeout.
  static Future<bool> show(
    FlutterLocalNotificationsPlugin plugin,
    CallRing ring, {
    required String receiverId,
    required L10n l10n,
  }) async {
    final now = DateTime.now();
    if (!ring.expiresAt.isAfter(now)) return false;
    await plugin.show(
      idOf(ring.eventId),
      ring.callerLabel,
      ring.ringText(l10n),
      detailsOf(ring, l10n, now: now),
      payload: payloadOf(ring, receiverId: receiverId),
    );
    return true;
  }

  static Future<void> cancel(String ringId) =>
      FlutterLocalNotificationsPlugin().cancel(idOf(ringId));
}

/// Declines from the notification without opening the app, in the isolate the
/// notification plugin starts for it.
@pragma('vm:entry-point')
Future<void> onCallRingNotificationAction(NotificationResponse response) async {
  if (response.actionId != CallRingNotification.declineAction) return;
  final notified = CallRingNotification.ringOf(response.payload);
  if (notified == null) return;
  try {
    final api = await ClientManager.sessionApiOf(notified.receiverId);
    await api?.sendMessage(
      notified.ring.room.id,
      CallEventTypes.callDecline,
      'decline${DateTime.now().microsecondsSinceEpoch}',
      MatrixRtcDatasourceImpl.declineContentOf(notified.ring.eventId),
    );
  } catch (error, stackTrace) {
    Logs().w('[Push] Call not declined', error, stackTrace);
  }
}
