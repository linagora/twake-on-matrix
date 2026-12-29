import 'package:matrix/matrix.dart';

extension TimelineLastEventExtension on Timeline {
  bool get isLiveWithoutLastEvent {
    final lastEventId = room.lastEvent?.eventId;
    return allowNewEvent &&
        lastEventId != null &&
        !events.any((event) => event.eventId == lastEventId);
  }
}
