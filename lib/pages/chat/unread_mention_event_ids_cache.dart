typedef UnreadMentionCacheKey = ({
  int eventCount,
  String? newestEventId,
  String readMarkerEventId,
  int highlightCount,
  int timelineRevision,
  Object? pushRules,
});

class UnreadMentionEventIdsCache {
  UnreadMentionCacheKey? _key;
  List<String> _eventIds = const [];

  List<String> eventIdsFor(
    UnreadMentionCacheKey key,
    List<String> Function() compute,
  ) {
    if (key != _key) {
      _eventIds = compute();
      _key = key;
    }
    return _eventIds;
  }
}
