import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';

abstract class SavedMessagesDatasource {
  Stream<List<SavedMessageRef>> watchSavedMessages();

  List<SavedMessageRef> readSavedMessages();

  Future<void> updateSavedMessages(SavedMessagesChange change);
}
