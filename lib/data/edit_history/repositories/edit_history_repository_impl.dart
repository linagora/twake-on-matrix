import 'package:twake_chat/data/edit_history/datasources/edit_history_datasource.dart';
import 'package:twake_chat/domain/edit_history/entities/message_version.dart';
import 'package:twake_chat/domain/edit_history/repositories/edit_history_repository.dart';

class EditHistoryRepositoryImpl implements EditHistoryRepository {
  const EditHistoryRepositoryImpl(this._datasource);

  final EditHistoryDatasource _datasource;

  @override
  Future<List<MessageVersion>> getEdits(String roomId, String eventId) =>
      _datasource.getEdits(roomId, eventId);
}
