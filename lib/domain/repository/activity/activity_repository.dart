import 'package:twake_chat/domain/model/activity/activity_item.dart';

/// The unread rooms, the followed threads and the missed calls of the account,
/// from the sync data held in memory.
abstract class ActivityRepository {
  /// The items now, then at each change.
  Stream<List<ActivityItem>> watchActivity();

  /// The unread mentions of the rooms and of their threads, and the unread
  /// missed calls, now then at each change.
  Stream<int> watchUnreadMentionCount();

  /// Reads the main timeline of the room and its threads.
  Future<void> markRoomRead(String roomId);
}
