import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';
import 'package:twake_chat/domain/meeting/usecases/watch_room_meetings_usecase.dart';

class _FakeRepository implements RoomMeetingsRepository {
  _FakeRepository(this.meetings);

  final List<RoomMeeting> meetings;

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) =>
      Stream.value(meetings);
}

class _OpenRepository implements RoomMeetingsRepository {
  _OpenRepository(this.meetings);

  final List<RoomMeeting> meetings;

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) =>
      Stream.multi((out) => out.add(meetings));
}

class _FailingRepository implements RoomMeetingsRepository {
  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) =>
      Stream.error(const FormatException('unreadable'));
}

final _now = DateTime(2026, 12, 14, 10);

RoomMeeting _timed(String id, {required int startsInHours, int hours = 1}) {
  final start = _now.add(Duration(hours: startsInHours));
  return RoomMeeting(
    id: id,
    meeting: Meeting(
      title: id,
      start: start,
      end: start.add(Duration(hours: hours)),
      isAllDay: false,
    ),
  );
}

RoomMeeting _allDay(String id, {required DateTime day, int days = 1}) =>
    RoomMeeting(
      id: id,
      meeting: Meeting(
        title: id,
        start: day,
        end: day.add(Duration(days: days)),
        isAllDay: true,
      ),
    );

Future<List<String>> _ids(List<RoomMeeting> stored) async {
  final result = await WatchRoomMeetingsUseCase(
    _FakeRepository(stored),
    clock: () => _now,
  ).execute('!room:example.org').first;
  return result.map((item) => item.id).toList();
}

void main() {
  test('lists the meetings soonest first', () async {
    expect(
      await _ids([
        _timed('late', startsInHours: 30),
        _timed('soon', startsInHours: 2),
        _timed('middle', startsInHours: 5),
      ]),
      ['soon', 'middle', 'late'],
    );
  });

  test('drops the meetings that have ended', () async {
    expect(
      await _ids([
        _timed('over', startsInHours: -5),
        _timed('ends-now', startsInHours: -1),
        _timed('running', startsInHours: -1, hours: 3),
      ]),
      ['running'],
    );
  });

  test('keeps an all-day meeting during its last day', () async {
    expect(
      await _ids([
        _allDay('today', day: DateTime.utc(2026, 12, 14)),
        _allDay('yesterday', day: DateTime.utc(2026, 12, 13)),
        _allDay('trip', day: DateTime.utc(2026, 12, 12), days: 3),
      ]),
      ['trip', 'today'],
    );
  });

  test('puts the meetings of a room without details last', () async {
    expect(
      await _ids([
        const RoomMeeting(id: 'b-missing'),
        _timed('known', startsInHours: 4),
        const RoomMeeting(id: 'a-missing'),
      ]),
      ['known', 'a-missing', 'b-missing'],
    );
  });

  test('passes on the error of the meetings it reads', () async {
    expect(
      WatchRoomMeetingsUseCase(
        _FailingRepository(),
      ).execute('!room:example.org').first,
      throwsA(isA<FormatException>()),
    );
  });

  test('gives no meeting when the room has none', () async {
    expect(await _ids(const []), isEmpty);
  });

  test('drops a meeting when it ends while the list is watched', () {
    fakeAsync((async) {
      final seen = <List<String>>[];
      final subscription =
          WatchRoomMeetingsUseCase(
                _OpenRepository([
                  _timed('first', startsInHours: 0),
                  _timed('second', startsInHours: 2),
                  _allDay('day', day: DateTime.utc(2026, 12, 14)),
                ]),
                clock: () => _now.add(async.elapsed),
              )
              .execute('!room:example.org')
              .listen((list) => seen.add([for (final item in list) item.id]));

      async.elapse(const Duration(hours: 1));
      expect(seen.last, ['day', 'second']);
      async.elapse(const Duration(days: 2));
      expect(seen.last, isEmpty);

      subscription.cancel();
      async.flushMicrotasks();
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('drops a meeting that ends while the list is filtered', () {
    fakeAsync((async) {
      var reads = 0;
      final seen = <List<String>>[];
      final subscription =
          WatchRoomMeetingsUseCase(
                _OpenRepository([
                  _timed('ending', startsInHours: -1, hours: 2),
                ]),
                clock: () => reads++ == 0
                    ? _now
                    : _now.add(const Duration(hours: 1)).add(async.elapsed),
              )
              .execute('!room:example.org')
              .listen((list) => seen.add([for (final item in list) item.id]));

      async.elapse(const Duration(hours: 1));
      expect(seen.last, isEmpty);

      subscription.cancel();
      async.flushMicrotasks();
    });
  });
}
