import 'package:matrix/matrix.dart';

abstract final class CallEventTypes {
  static const String callMember = 'org.matrix.msc3401.call.member';
  static const String callNotify = 'org.matrix.msc4075.call.notify';
  static const String callDecline = 'org.matrix.msc4310.rtc.decline';
  static const String callDeclineStable = 'm.rtc.decline';

  /// Marks the message that opens the thread of a call, as Twake Space Chat
  /// sends it when a call starts.
  static const String callThreadKey = 'app.twake.chat.call_thread';

  /// The line a caller writes when leaving a call it rang (DECISION.md D31).
  static const String callLine = 'app.twake.chat.call';

  static const _prefixes = ['m.call.', 'org.matrix.call.', 'com.famedly.call.'];

  /// A call started without ringing: a MatrixRTC notification that is not a
  /// ring, legacy one included.
  static bool isCallStarted(String type, Map<String, Object?> content) =>
      switch (type) {
        RtcNotificationContent.eventType =>
          content['notification_type'] == 'notification',
        callNotify => content['notify_type'] == 'notify',
        _ => false,
      };

  /// A call notification that names other people only: not for [userId].
  static bool mentionsOnlyOthers(Map<String, Object?> content, String userId) {
    final mentions = content['m.mentions'];
    if (mentions is! Map || mentions['room'] == true) return false;
    final userIds = mentions['user_ids'];
    return userIds is List && userIds.isNotEmpty && !userIds.contains(userId);
  }

  /// Call signalling and MatrixRTC events, legacy ones included.
  static bool isCallEvent(String type) =>
      type == callMember ||
      type == RtcNotificationContent.eventType ||
      type == callNotify ||
      type == callDecline ||
      type == callDeclineStable ||
      _prefixes.any(type.startsWith);

  /// The MatrixRTC notification that starts a call, ringing or not.
  static bool isCallNotification(String type) =>
      type == RtcNotificationContent.eventType || type == callNotify;

  /// A call notification that rings: never a line of the chat (D12).
  static bool isRing(String type, Map<String, Object?> content) =>
      isCallNotification(type) && !isCallStarted(type, content);
}
