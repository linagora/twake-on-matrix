import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/unread_mention/entities/timeline_mention_entry.dart';
import 'package:twake_chat/domain/unread_mention/policy/unread_mention_policy.dart';

void main() {
  const policy = UnreadMentionPolicy();
  const readMarker = r'$read';

  TimelineMentionEntry message(String eventId) => TimelineMentionEntry(
    eventId: eventId,
    mentionsUser: false,
    isThreadReply: false,
  );

  TimelineMentionEntry mention(String eventId, {bool isThreadReply = false}) =>
      TimelineMentionEntry(
        eventId: eventId,
        mentionsUser: true,
        isThreadReply: isThreadReply,
      );

  group('UnreadMentionPolicy.unreadCount', () {
    final cases =
        <
          ({String name, List<String> newestFirst, String marker, int expected})
        >[
          (
            name: 'counts the messages newer than the read marker',
            newestFirst: [r'$b', r'$a', readMarker, r'$old'],
            marker: readMarker,
            expected: 2,
          ),
          (
            name: 'is zero when the read marker is the newest message',
            newestFirst: [readMarker, r'$old'],
            marker: readMarker,
            expected: 0,
          ),
          (
            name: 'is zero when the read marker is not loaded',
            newestFirst: [r'$b', r'$a'],
            marker: readMarker,
            expected: 0,
          ),
          (
            name: 'is zero when the read marker is empty',
            newestFirst: [r'$b', r'$a'],
            marker: '',
            expected: 0,
          ),
        ];

    for (final testCase in cases) {
      test(testCase.name, () {
        expect(
          policy.unreadCount(
            testCase.newestFirst,
            readMarkerEventId: testCase.marker,
          ),
          testCase.expected,
        );
      });
    }
  });

  group('UnreadMentionPolicy.unreadMentionIds', () {
    final cases =
        <
          ({
            String name,
            List<TimelineMentionEntry> unreadNewestFirst,
            List<String> expected,
          })
        >[
          (
            name: 'lists nothing when no unread message mentions',
            unreadNewestFirst: [message(r'$b'), message(r'$a')],
            expected: [],
          ),
          (
            name: 'lists the one unread mention',
            unreadNewestFirst: [message(r'$b'), mention(r'$a')],
            expected: [r'$a'],
          ),
          (
            name: 'lists several mentions oldest first',
            unreadNewestFirst: [mention(r'$c'), message(r'$b'), mention(r'$a')],
            expected: [r'$a', r'$c'],
          ),
          (
            name: 'skips a mention inside a thread',
            unreadNewestFirst: [
              mention(r'$b'),
              mention(r'$reply', isThreadReply: true),
            ],
            expected: [r'$b'],
          ),
        ];

    for (final testCase in cases) {
      test(testCase.name, () {
        expect(
          policy.unreadMentionIds(testCase.unreadNewestFirst),
          testCase.expected,
        );
      });
    }
  });

  group('UnreadMentionPolicy.nextMentionId', () {
    const unread = [r'$a', r'$b', r'$c'];

    test('has no target without unread mentions', () {
      expect(policy.nextMentionId(const []), isNull);
    });

    test('starts at the oldest unread mention', () {
      expect(policy.nextMentionId(unread), r'$a');
    });

    test('goes to the mention after the last one jumped to', () {
      expect(policy.nextMentionId(unread, lastJumpedEventId: r'$a'), r'$b');
    });

    test('goes back to the oldest after the newest', () {
      expect(policy.nextMentionId(unread, lastJumpedEventId: r'$c'), r'$a');
    });

    test('starts again at the oldest when the last one jumped to is read', () {
      expect(
        policy.nextMentionId(const [r'$c'], lastJumpedEventId: r'$a'),
        r'$c',
      );
    });
  });
}
