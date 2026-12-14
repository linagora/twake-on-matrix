import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';

class WatchRoomMeetingsUseCase {
  const WatchRoomMeetingsUseCase(
    this._repository, {
    DateTime Function() clock = DateTime.now,
  }) : _clock = clock;

  final RoomMeetingsRepository _repository;
  final DateTime Function() _clock;

  Stream<List<RoomMeeting>> execute(String roomId) =>
      _repository.watchRoomMeetings(roomId).map(_upcoming);

  List<RoomMeeting> _upcoming(List<RoomMeeting> meetings) {
    final now = _clock();
    final kept = meetings.where((item) => !_hasEnded(item.meeting, now));
    return kept.toList()..sort(_bySoonest);
  }

  bool _hasEnded(Meeting? meeting, DateTime now) {
    if (meeting == null) return false;
    if (!meeting.isAllDay) return !meeting.end.isAfter(now);
    return !DateTime.utc(now.year, now.month, now.day).isBefore(meeting.end);
  }

  int _bySoonest(RoomMeeting a, RoomMeeting b) {
    final first = a.meeting;
    final second = b.meeting;
    if (first == null || second == null) {
      if (first == second) return a.id.compareTo(b.id);
      return first == null ? 1 : -1;
    }
    final byStart = _startOf(first).compareTo(_startOf(second));
    return byStart != 0 ? byStart : a.id.compareTo(b.id);
  }

  DateTime _startOf(Meeting meeting) => meeting.isAllDay
      ? DateTime(meeting.start.year, meeting.start.month, meeting.start.day)
      : meeting.start.toLocal();
}
