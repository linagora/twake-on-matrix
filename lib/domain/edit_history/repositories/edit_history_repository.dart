import 'package:twake_chat/domain/edit_history/entities/message_version.dart';

abstract class EditHistoryRepository {
  Future<List<MessageVersion>> getEdits(String roomId, String eventId);
}
