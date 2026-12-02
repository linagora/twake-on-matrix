import 'package:twake_chat/domain/edit_history/entities/message_version.dart';

abstract class EditHistoryDatasource {
  Future<List<MessageVersion>> getEdits(String roomId, String eventId);
}
