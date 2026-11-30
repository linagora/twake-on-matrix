import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_candidate.dart';
import 'package:twake_chat/domain/timeline_jump/policy/timeline_jump_landing_policy.dart';

void main() {
  final from = DateTime(2026, 3, 14, 12);

  TimelineJumpCandidate candidate(
    String eventId, {
    required int minutesFromTarget,
    bool isVisible = true,
  }) => TimelineJumpCandidate(
    eventId: eventId,
    originServerTs: from.add(Duration(minutes: minutesFromTarget)),
    isVisible: isVisible,
  );

  String? landing(List<TimelineJumpCandidate> candidates) =>
      const TimelineJumpLandingPolicy().landingEventId(
        candidates: candidates,
        from: from,
      );

  group('TimelineJumpLandingPolicy.landingEventId', () {
    test('whenTheTargetIsVisible_landsOnIt', () {
      expect(
        landing([
          candidate(r'$before', minutesFromTarget: -5),
          candidate(r'$target', minutesFromTarget: 0),
          candidate(r'$after', minutesFromTarget: 5),
        ]),
        r'$target',
      );
    });

    test('whenTheTargetIsHidden_landsOnTheNextVisibleAfterIt', () {
      expect(
        landing([
          candidate(r'$before', minutesFromTarget: -5),
          candidate(r'$target', minutesFromTarget: 0, isVisible: false),
          candidate(r'$later', minutesFromTarget: 30),
          candidate(r'$hiddenSoon', minutesFromTarget: 1, isVisible: false),
          candidate(r'$soon', minutesFromTarget: 2),
        ]),
        r'$soon',
      );
    });

    test('whenNothingVisibleComesAfter_landsOnTheLastVisibleBefore', () {
      expect(
        landing([
          candidate(r'$long ago', minutesFromTarget: -60),
          candidate(r'$justBefore', minutesFromTarget: -1),
          candidate(r'$target', minutesFromTarget: 0, isVisible: false),
          candidate(r'$hiddenAfter', minutesFromTarget: 3, isVisible: false),
        ]),
        r'$justBefore',
      );
    });

    test('whenNoEventIsVisible_landsNowhere', () {
      expect(
        landing([
          candidate(r'$target', minutesFromTarget: 0, isVisible: false),
          candidate(r'$hidden', minutesFromTarget: 1, isVisible: false),
        ]),
        isNull,
      );
    });

    test('withoutEvents_landsNowhere', () {
      expect(landing(const []), isNull);
    });
  });
}
