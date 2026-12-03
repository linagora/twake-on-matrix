import 'package:twake_chat/domain/seen_by/entities/read_receipt.dart';

class MessageReadersPolicy {
  const MessageReadersPolicy();

  List<ReadReceipt> readersOf({
    required String eventId,
    required List<String> eventIdsNewestFirst,
    required List<ReadReceipt> receiptsInScope,
    required Set<String> excludedUserIds,
  }) {
    final coveredEventIds = _coveredEventIds(eventId, eventIdsNewestFirst);
    final latestByUser = <String, ReadReceipt>{};
    final counted = receiptsInScope.where(
      (receipt) =>
          coveredEventIds.contains(receipt.eventId) &&
          !excludedUserIds.contains(receipt.userId),
    );
    for (final receipt in counted) {
      latestByUser.update(
        receipt.userId,
        (kept) => _laterOf(kept, receipt),
        ifAbsent: () => receipt,
      );
    }
    return latestByUser.values.toList()..sort(_newestReadFirst);
  }

  ReadReceipt _laterOf(ReadReceipt kept, ReadReceipt candidate) =>
      candidate.readAt.isAfter(kept.readAt) ? candidate : kept;

  Set<String> _coveredEventIds(
    String eventId,
    List<String> eventIdsNewestFirst,
  ) {
    final index = eventIdsNewestFirst.indexOf(eventId);
    if (index < 0) return {eventId};
    return eventIdsNewestFirst.take(index + 1).toSet();
  }

  int _newestReadFirst(ReadReceipt a, ReadReceipt b) {
    final byReadAt = b.readAt.compareTo(a.readAt);
    if (byReadAt != 0) return byReadAt;
    return a.userId.compareTo(b.userId);
  }
}
