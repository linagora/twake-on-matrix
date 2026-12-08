import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/utils/extension/basic_event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_relation_extension.dart';

extension MovableMessageExtension on Event {
  static const Set<String> _copyableMessageTypes = {
    MessageTypes.Text,
    MessageTypes.Emote,
    MessageTypes.Image,
    MessageTypes.Video,
    MessageTypes.Audio,
    MessageTypes.File,
    MessageTypes.Location,
  };

  MovableMessage toMovableMessage({
    required Timeline timeline,
    required bool startsThread,
    required bool inThreadScreen,
  }) {
    final quotedEventId = inReplyToEventId(includingFallback: false);
    return MovableMessage(
      roomId: room.id,
      eventId: eventId,
      quotedEventId: quotedEventId,
      traits: {
        ..._ownTraits,
        if (inThreadScreen || threadRootId != null)
          MovableMessageTrait.inThread,
        if (startsThread) MovableMessageTrait.startsThread,
        if (_isDeletedIn(timeline, quotedEventId))
          MovableMessageTrait.quotesDeletedMessage,
      },
    );
  }

  Set<MovableMessageTrait> get _ownTraits => {
    if (isOwnMessage) MovableMessageTrait.own,
    if (status.isSynced) MovableMessageTrait.sent,
    if (_hasCopyableType) MovableMessageTrait.copyableType,
    if (canDelete) MovableMessageTrait.redactable,
    if (room.canPostMessages) MovableMessageTrait.postable,
  };

  Map<String, Object?> threadCopyContent(Timeline timeline) =>
      getDisplayEventWithoutEditEvent(timeline).formatContentForwards();

  bool get _hasCopyableType =>
      type == EventTypes.Message &&
      !redacted &&
      _copyableMessageTypes.contains(messageType);

  bool _isDeletedIn(Timeline timeline, String? eventId) =>
      eventId != null &&
      timeline.events.firstWhereOrNull((e) => e.eventId == eventId)?.redacted ==
          true;
}
