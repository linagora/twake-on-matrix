import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/poll/models/poll_event_reader.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';

class PollEditResolver {
  const PollEditResolver({PollEventReader reader = const PollEventReader()})
    : _reader = reader;

  final PollEventReader _reader;

  PollStart current(PollStart original, Iterable<Event> related) {
    var start = original;
    Event? applied;
    for (final event in related) {
      final edited = _editBy(original.creatorId, event);
      if (edited == null) continue;
      if (applied != null && !_isMoreRecent(event, applied)) continue;
      start = edited;
      applied = event;
    }
    return start;
  }

  bool _isMoreRecent(Event event, Event other) {
    final byTime = event.originServerTs.compareTo(other.originServerTs);
    return byTime != 0
        ? byTime > 0
        : event.eventId.compareTo(other.eventId) > 0;
  }

  PollStart? _editBy(String creatorId, Event event) =>
      event.relationshipType == RelationshipTypes.edit &&
          event.senderId == creatorId
      ? _reader.readEdit(event, creatorId)
      : null;
}
