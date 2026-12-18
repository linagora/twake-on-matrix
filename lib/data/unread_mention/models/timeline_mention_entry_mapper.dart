import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/unread_mention/entities/timeline_mention_entry.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/push_off_rule_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_relation_extension.dart';

class TimelineMentionEntryMapper {
  const TimelineMentionEntryMapper();

  List<TimelineMentionEntry> toEntries(
    Iterable<Event> events, {
    required Client client,
  }) {
    final pushRules = client.inAppPushruleEvaluator;
    return events
        .map(
          (event) =>
              toEntry(event, pushRules: pushRules, ownUserId: client.userID),
        )
        .toList();
  }

  TimelineMentionEntry toEntry(
    Event event, {
    required PushruleEvaluator pushRules,
    required String? ownUserId,
  }) => TimelineMentionEntry(
    eventId: event.eventId,
    mentionsUser:
        event.senderId != ownUserId &&
        event.isVisibleInGui &&
        pushRules.match(event).highlight,
    isThreadReply: event.threadRootId != null,
  );
}
