import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_message_items_repository.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';

class WatchSavedActivityUseCase {
  const WatchSavedActivityUseCase(this._savedMessages, this._items);

  final SavedMessagesRepository _savedMessages;
  final SavedMessageItemsRepository _items;

  Stream<List<ActivityItem>> execute() {
    final loaded = <SavedMessageRef, ActivityItem>{};
    return _savedMessages.watchSavedMessages().asyncMap((refs) async {
      final items = <ActivityItem>[];
      for (final ref in refs) {
        final item = loaded[ref] ?? await _items.activityItemOf(ref);
        if (item.isInLoadedHistory) loaded[ref] = item;
        items.add(item);
      }
      final kept = refs.toSet();
      loaded.removeWhere((ref, _) => !kept.contains(ref));
      return items;
    });
  }
}
