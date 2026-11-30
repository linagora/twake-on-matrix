import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_message_items_repository.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';

class WatchSavedActivityUseCase {
  const WatchSavedActivityUseCase(this._savedMessages, this._items);

  final SavedMessagesRepository _savedMessages;
  final SavedMessageItemsRepository _items;

  Stream<List<ActivityItem>> execute() {
    final resolved = <SavedMessageRef, Future<ActivityItem>>{};
    return _savedMessages.watchSavedMessages().asyncMap((refs) {
      final kept = refs.toSet();
      resolved.removeWhere((ref, _) => !kept.contains(ref));
      return Future.wait([
        for (final ref in refs) resolved[ref] ??= _items.activityItemOf(ref),
      ]);
    });
  }
}
