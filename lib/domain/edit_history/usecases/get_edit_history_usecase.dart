import 'package:twake_chat/domain/edit_history/entities/message_version.dart';
import 'package:twake_chat/domain/edit_history/repositories/edit_history_repository.dart';

final class GetEditHistoryUseCase {
  const GetEditHistoryUseCase(this._repository);

  final EditHistoryRepository _repository;

  Future<List<MessageVersion>> execute({
    required String roomId,
    required String eventId,
    required MessageVersion original,
  }) async {
    final edits = await _repository.getEdits(roomId, eventId);
    final byAuthor = [
      for (final edit in edits)
        if (edit.senderId == original.senderId) edit,
    ]..sort((a, b) => b.sentAt.compareTo(a.sentAt));
    return [...byAuthor, original];
  }
}
