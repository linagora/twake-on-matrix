import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/matrix_events/event_type_rules.dart';
import 'package:twake_chat/domain/matrix_events/event_visibility_resolver.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';

import '../usecase/room/send_text_message_interactor_test.mocks.dart';

class _Events {
  _Events() {
    when(room.id).thenReturn('!room:example.com');
  }

  final room = MockRoom();

  Event of(String type) => Event(
    type: type,
    content: {
      type: <String, Object?>{},
      'm.relates_to': {'rel_type': 'm.reference', 'event_id': r'$poll'},
    },
    eventId: '\$$type',
    senderId: '@alice:example.com',
    originServerTs: DateTime.utc(2026, 12, 3),
    room: room,
  );
}

void main() {
  final hideUnknownEvents = AppConfig.hideUnknownEvents;
  tearDown(() => AppConfig.hideUnknownEvents = hideUnknownEvents);

  test('a poll start shows when unknown events are hidden', _startShows);
  test('votes and ends never show, even with unknown events', _relatedHidden);
  test('a poll start is a message bubble with a chat-list preview', _isMessage);
}

void _startShows() {
  AppConfig.hideUnknownEvents = true;
  for (final type in PollEventTypes.starts) {
    final start = _Events().of(type);
    expect(EventVisibilityResolver.isVisibleInTimeline(start), isTrue);
  }
}

void _relatedHidden() {
  AppConfig.hideUnknownEvents = false;
  final events = _Events();
  for (final type in {...PollEventTypes.responses, ...PollEventTypes.ends}) {
    expect(
      EventVisibilityResolver.isVisibleInTimeline(events.of(type)),
      isFalse,
    );
    expect(
      EventVisibilityResolver.isEligibleForChatListPreviewSync(events.of(type)),
      isFalse,
    );
  }
}

void _isMessage() {
  for (final type in PollEventTypes.starts) {
    expect(EventTypeRules.userContentTypes, contains(type));
    expect(EventTypeRules.messageContentTypes, contains(type));
    expect(
      EventVisibilityResolver.isEligibleForChatListPreviewSync(
        _Events().of(type),
      ),
      isTrue,
    );
  }
}
