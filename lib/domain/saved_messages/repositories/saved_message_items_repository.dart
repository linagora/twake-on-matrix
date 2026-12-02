import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';

abstract class SavedMessageItemsRepository {
  Future<ActivityItem> activityItemOf(SavedMessageRef ref);
}
