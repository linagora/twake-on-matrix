import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';

void main() {
  test('call signalling and MatrixRTC events are call events', () {
    for (final type in [
      CallEventTypes.callMember,
      RtcNotificationContent.eventType,
      CallEventTypes.callNotify,
      CallEventTypes.callDecline,
      CallEventTypes.callDeclineStable,
      EventTypes.CallInvite,
      EventTypes.CallAnswer,
      EventTypes.CallHangup,
      EventTypes.CallCandidates,
      EventTypes.CallReject,
      EventTypes.CallSelectAnswer,
      EventTypes.CallNegotiate,
      EventTypes.GroupCallMember,
      'org.matrix.call.sdp_stream_metadata_changed',
    ]) {
      expect(CallEventTypes.isCallEvent(type), isTrue, reason: type);
    }
  });

  test('messages and room state are not call events', () {
    for (final type in [
      EventTypes.Message,
      EventTypes.Encrypted,
      EventTypes.RoomMember,
      'm.callback',
    ]) {
      expect(CallEventTypes.isCallEvent(type), isFalse, reason: type);
    }
  });

  test('a call notification that does not ring starts a call', () {
    expect(
      CallEventTypes.isCallStarted(RtcNotificationContent.eventType, {
        'notification_type': 'notification',
      }),
      isTrue,
    );
    expect(
      CallEventTypes.isCallStarted(CallEventTypes.callNotify, {
        'notify_type': 'notify',
      }),
      isTrue,
    );
  });

  test('a ring, a wrong key or another type does not start a call', () {
    for (final (type, content) in [
      (RtcNotificationContent.eventType, {'notification_type': 'ring'}),
      (CallEventTypes.callNotify, {'notify_type': 'ring'}),
      (RtcNotificationContent.eventType, {'notify_type': 'notify'}),
      (CallEventTypes.callNotify, {'notification_type': 'notification'}),
      (EventTypes.Message, {'notification_type': 'notification'}),
    ]) {
      expect(
        CallEventTypes.isCallStarted(type, content),
        isFalse,
        reason: '$type $content',
      );
    }
  });
}
