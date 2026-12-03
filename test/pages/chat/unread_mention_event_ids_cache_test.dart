import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/unread_mention_event_ids_cache.dart';

void main() {
  final pushRules = Object();
  final key = (
    eventCount: 3,
    newestEventId: r'$new',
    readMarkerEventId: r'$read',
    highlightCount: 1,
    timelineRevision: 0,
    pushRules: pushRules,
  );
  late UnreadMentionEventIdsCache cache;
  late int computations;

  setUp(() {
    cache = UnreadMentionEventIdsCache();
    computations = 0;
  });

  List<String> eventIdsFor(UnreadMentionCacheKey key) =>
      cache.eventIdsFor(key, () {
        computations++;
        return ['mention-$computations'];
      });

  test('computes the list once while nothing changes', () {
    final first = eventIdsFor(key);
    final second = eventIdsFor(key);

    expect(computations, 1);
    expect(second, first);
  });

  final changes = <({String name, UnreadMentionCacheKey changed})>[
    (
      name: 'the timeline grows',
      changed: (
        eventCount: 4,
        newestEventId: r'$newer',
        readMarkerEventId: r'$read',
        highlightCount: 1,
        timelineRevision: 0,
        pushRules: pushRules,
      ),
    ),
    (
      name: 'the read marker moves',
      changed: (
        eventCount: 3,
        newestEventId: r'$new',
        readMarkerEventId: r'$new',
        highlightCount: 1,
        timelineRevision: 0,
        pushRules: pushRules,
      ),
    ),
    (
      name: 'the highlight count changes',
      changed: (
        eventCount: 3,
        newestEventId: r'$new',
        readMarkerEventId: r'$read',
        highlightCount: 2,
        timelineRevision: 0,
        pushRules: pushRules,
      ),
    ),
    (
      name: 'an event in the timeline changes',
      changed: (
        eventCount: 3,
        newestEventId: r'$new',
        readMarkerEventId: r'$read',
        highlightCount: 1,
        timelineRevision: 1,
        pushRules: pushRules,
      ),
    ),
    (
      name: 'the push rules change',
      changed: (
        eventCount: 3,
        newestEventId: r'$new',
        readMarkerEventId: r'$read',
        highlightCount: 1,
        timelineRevision: 0,
        pushRules: Object(),
      ),
    ),
  ];

  for (final change in changes) {
    test('computes the list again when ${change.name}', () {
      eventIdsFor(key);
      eventIdsFor(change.changed);

      expect(computations, 2);
    });
  }
}
