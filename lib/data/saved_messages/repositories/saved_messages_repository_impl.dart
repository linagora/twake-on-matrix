import 'package:twake_chat/data/saved_messages/datasources/saved_message_items_datasource.dart';
import 'package:twake_chat/data/saved_messages/datasources/saved_messages_datasource.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_message_items_repository.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';

class SavedMessagesRepositoryImpl implements SavedMessagesRepository {
  const SavedMessagesRepositoryImpl(this._datasource);

  final SavedMessagesDatasource _datasource;

  @override
  Stream<List<SavedMessageRef>> watchSavedMessages() =>
      _datasource.watchSavedMessages();

  @override
  List<SavedMessageRef> readSavedMessages() => _datasource.readSavedMessages();

  @override
  Future<void> updateSavedMessages(SavedMessagesChange change) =>
      _datasource.updateSavedMessages(change);
}

class SavedMessageItemsRepositoryImpl implements SavedMessageItemsRepository {
  const SavedMessageItemsRepositoryImpl(this._datasource);

  final SavedMessageItemsDatasource _datasource;

  @override
  Future<ActivityItem> activityItemOf(SavedMessageRef ref) =>
      _datasource.activityItemOf(ref);
}
