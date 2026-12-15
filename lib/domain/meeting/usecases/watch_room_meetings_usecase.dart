import 'dart:async';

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

  Stream<List<RoomMeeting>> execute(String roomId) => Stream.multi((out) {
    Timer? nextEnd;
    void emit(List<RoomMeeting> meetings) {
      nextEnd?.cancel();
      final now = _clock();
      final upcoming = _upcoming(meetings, now);
      out.add(upcoming);
      final wait = _untilNextEnd(upcoming, now);
      if (wait != null && wait > Duration.zero) {
        nextEnd = Timer(wait, () => emit(upcoming));
      }
    }

    final source = _repository
        .watchRoomMeetings(roomId)
        .listen(
          emit,
          onError: out.addError,
          onDone: () {
            nextEnd?.cancel();
            out.close();
          },
        );
    out.onCancel = () {
      nextEnd?.cancel();
      return source.cancel();
    };
  });

  List<RoomMeeting> _upcoming(List<RoomMeeting> meetings, DateTime now) {
    final kept = meetings.where((item) => !_hasEnded(item.meeting, now));
    return kept.toList()..sort(_bySoonest);
  }

  bool _hasEnded(Meeting? meeting, DateTime now) {
    if (meeting == null) return false;
    if (!meeting.isAllDay) return !meeting.end.isAfter(now);
    final today = now.toLocal();
    return !DateTime.utc(
      today.year,
      today.month,
      today.day,
    ).isBefore(meeting.end);
  }

  Duration? _untilNextEnd(List<RoomMeeting> meetings, DateTime now) {
    final ends = [
      for (final meeting in meetings.map((item) => item.meeting).nonNulls)
        _endOf(meeting),
    ]..sort();
    return ends.isEmpty ? null : ends.first.difference(now);
  }

  DateTime _endOf(Meeting meeting) => meeting.isAllDay
      ? DateTime(meeting.end.year, meeting.end.month, meeting.end.day)
      : meeting.end;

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
