import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';

typedef SavedMessagesChange =
    List<SavedMessageRef> Function(List<SavedMessageRef> latest);

abstract class SavedMessagesRepository {
  Stream<List<SavedMessageRef>> watchSavedMessages();

  List<SavedMessageRef> readSavedMessages();

  Future<void> updateSavedMessages(SavedMessagesChange change);
}
