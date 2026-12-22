import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/matrix_events/event_visibility_resolver.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';

import '../../fake_client.dart';

void main() {
  late Room room;
  final l10n = lookupL10n(const Locale('en'));
  final hideUnknownEvents = AppConfig.hideUnknownEvents;
  tearDown(() => AppConfig.hideUnknownEvents = hideUnknownEvents);

  setUpAll(() async {
    room = Room(id: '!room:example.org', client: await getClient());
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomMember,
        content: {'membership': 'join', 'displayname': 'Bob'},
        senderId: '@bob:example.org',
        stateKey: '@bob:example.org',
      ),
    );
  });

  Event notification({
    String sender = '@bob:example.org',
    String kind = 'notification',
    String type = RtcNotificationContent.eventType,
  }) => Event(
    content: type == CallEventTypes.callNotify
        ? {'notify_type': kind == 'ring' ? 'ring' : 'notify'}
        : {
            'notification_type': kind,
            'sender_ts': 1000,
            'm.mentions': {'room': true},
            'm.call.intent': 'video',
          },
    type: type,
    eventId: r'$call',
    senderId: sender,
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1000),
    room: room,
  );

  test('a call started without ringing names who started it', () async {
    final event = notification();

    expect(event.isCallStarted, isTrue);
    expect(
      event.calcLocalizedBodyFallbackRemoveBreakLine(l10n),
      'Bob started a call',
    );
    expect(
      await event.calcLocalizedBodyRemoveBreakLine(l10n),
      'Bob started a call',
    );
  });

  test('the caller reads « You started a call »', () {
    final event = notification(sender: room.client.userID!);

    expect(
      event.calcLocalizedBodyFallbackRemoveBreakLine(l10n),
      'You started a call',
    );
  });

  test('the legacy call.notify without ringing is read the same', () {
    final event = notification(type: CallEventTypes.callNotify);

    expect(event.isCallStarted, isTrue);
    expect(
      event.calcLocalizedBodyFallbackRemoveBreakLine(l10n),
      'Bob started a call',
    );
  });

  test('it shows in the timeline and in the chat list', () {
    AppConfig.hideUnknownEvents = true;
    for (final type in [
      RtcNotificationContent.eventType,
      CallEventTypes.callNotify,
    ]) {
      final event = notification(type: type);

      expect(EventVisibilityResolver.isVisibleInTimeline(event), isTrue);
      expect(
        EventVisibilityResolver.isEligibleForChatListPreviewSync(event),
        isTrue,
      );
    }
  });

  test('a ring never shows, whatever the setting for unknown events', () async {
    AppConfig.hideUnknownEvents = false;
    for (final type in [
      RtcNotificationContent.eventType,
      CallEventTypes.callNotify,
    ]) {
      final ring = notification(type: type, kind: 'ring');

      expect(ring.isCallStarted, isFalse);
      expect(CallEventTypes.isRing(ring.type, ring.content), isTrue);
      expect(EventVisibilityResolver.isVisibleInTimeline(ring), isFalse);
      expect(
        EventVisibilityResolver.isEligibleForChatListPreviewSync(ring),
        isFalse,
      );
      expect(
        await EventVisibilityResolver.isEligibleForChatListPreview(room, ring),
        isFalse,
      );
    }
  });

  test('a deleted call start is no card', () {
    final event = Event(
      content: {},
      type: RtcNotificationContent.eventType,
      eventId: r'$gone',
      senderId: '@bob:example.org',
      originServerTs: DateTime.now(),
      unsigned: {
        'redacted_because': {
          'type': EventTypes.Redaction,
          'content': <String, Object?>{},
          'event_id': r'$redaction',
          'sender': '@bob:example.org',
          'origin_server_ts': 0,
        },
      },
      room: room,
    );

    expect(event.isCallStarted, isFalse);
    expect(EventVisibilityResolver.isVisibleInTimeline(event), isFalse);
  });

  test('the notification of a call is a room preview of the client', () {
    final client = TwakeClient('testclient', database: MockDatabase());

    expect(
      client.roomPreviewLastEvents,
      containsAll([
        RtcNotificationContent.eventType,
        CallEventTypes.callNotify,
      ]),
    );
  });
}
