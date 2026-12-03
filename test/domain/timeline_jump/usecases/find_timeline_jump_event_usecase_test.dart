import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_hit.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_target.dart';
import 'package:twake_chat/domain/timeline_jump/exceptions/timeline_jump_exception.dart';
import 'package:twake_chat/domain/timeline_jump/usecases/find_timeline_jump_event_usecase.dart';

import '../fake_timeline_jump_repository.dart';

void main() {
  const roomId = '!room:hs';

  Future<DateTime> requestedFrom(TimelineJumpTarget target) async {
    final repository = FakeTimelineJumpRepository();
    await FindTimelineJumpEventUseCase(
      repository,
    ).execute(roomId: roomId, target: target);
    return repository.requests.single.from;
  }

  group('FindTimelineJumpEventUseCase', () {
    test('execute_toStart_asksFromTheEpoch', () async {
      final from = await requestedFrom(const TimelineJumpTarget.start());

      expect(from.millisecondsSinceEpoch, 0);
    });

    test('execute_toADayWithATime_asksFromItsLocalMidnight', () async {
      final from = await requestedFrom(
        TimelineJumpTarget.day(DateTime(2026, 3, 14, 15, 42, 7, 300)),
      );

      expect(from, DateTime(2026, 3, 14));
      expect(from.isUtc, isFalse);
    });

    test('execute_toADayAtMidnight_keepsThatMidnight', () async {
      final from = await requestedFrom(
        TimelineJumpTarget.day(DateTime(2025, 12, 31)),
      );

      expect(from, DateTime(2025, 12, 31));
    });

    test('execute_toAUtcDay_asksFromTheMidnightOfThatCalendarDay', () async {
      final from = await requestedFrom(
        TimelineJumpTarget.day(DateTime.utc(2026, 1, 2, 23, 59)),
      );

      expect(from, DateTime(2026, 1, 2));
    });

    test('execute_whenAnEventIsFound_returnsItsIdAndTimeForTheRoom', () async {
      final sentAt = DateTime(2024, 5, 6, 7, 8);
      final repository = FakeTimelineJumpRepository(
        eventId: r'$first',
        originServerTs: sentAt,
      );

      final hit = await FindTimelineJumpEventUseCase(
        repository,
      ).execute(roomId: roomId, target: const TimelineJumpTarget.start());

      expect(hit, TimelineJumpHit(eventId: r'$first', originServerTs: sentAt));
      expect(repository.requests.single.roomId, roomId);
    });

    test('execute_whenNoEventIsFound_throwsNoEvent', () {
      final repository = FakeTimelineJumpRepository(
        error: const TimelineJumpNoEventException(roomId: roomId),
      );

      expect(
        FindTimelineJumpEventUseCase(
          repository,
        ).execute(roomId: roomId, target: const TimelineJumpTarget.start()),
        throwsA(isA<TimelineJumpNoEventException>()),
      );
    });
  });
}
