import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';

extension RoomMeetingLinksExtension on Room {
  Map<String, StrippedStateEvent> get meetingLinks => {
    for (final link in (states[Meeting.contentKey] ?? const {}).entries)
      if (link.value.content.isNotEmpty) link.key: link.value,
  };
}
