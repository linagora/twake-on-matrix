import 'package:twake_chat/domain/unread_mention/entities/timeline_mention_entry.dart';

class UnreadMentionPolicy {
  const UnreadMentionPolicy();

  int unreadCount(
    List<String> eventIdsNewestFirst, {
    required String readMarkerEventId,
  }) {
    final readMarkerIndex = eventIdsNewestFirst.indexOf(readMarkerEventId);
    return readMarkerIndex < 0 ? 0 : readMarkerIndex;
  }

  List<String> unreadMentionIds(
    List<TimelineMentionEntry> unreadEntriesNewestFirst,
  ) => unreadEntriesNewestFirst
      .where((entry) => entry.mentionsUser && !entry.isThreadReply)
      .map((entry) => entry.eventId)
      .toList()
      .reversed
      .toList();

  String? nextMentionId(
    List<String> unreadMentionIdsOldestFirst, {
    String? lastJumpedEventId,
  }) {
    if (unreadMentionIdsOldestFirst.isEmpty) return null;
    final nextIndex =
        unreadMentionIdsOldestFirst.indexWhere(
          (eventId) => eventId == lastJumpedEventId,
        ) +
        1;
    return nextIndex < unreadMentionIdsOldestFirst.length
        ? unreadMentionIdsOldestFirst[nextIndex]
        : unreadMentionIdsOldestFirst.first;
  }
}
