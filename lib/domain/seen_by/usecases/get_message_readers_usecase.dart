import 'package:twake_chat/domain/seen_by/entities/message_reader.dart';
import 'package:twake_chat/domain/seen_by/entities/seen_by_message.dart';
import 'package:twake_chat/domain/seen_by/policy/message_readers_policy.dart';
import 'package:twake_chat/domain/seen_by/repositories/message_readers_repository.dart';

final class GetMessageReadersUseCase {
  const GetMessageReadersUseCase(this._repository, this._policy);

  final MessageReadersRepository _repository;

  final MessageReadersPolicy _policy;

  Future<List<MessageReader>> execute(
    SeenByMessage message, {
    List<String> loadedEventIdsNewestFirst = const [],
  }) async {
    final receipts = await _repository.receiptsOf(
      message,
      loadedEventIdsNewestFirst: loadedEventIdsNewestFirst,
    );
    final kept = _policy.readersOf(
      eventId: message.eventId,
      eventIdsNewestFirst: receipts.eventIdsNewestFirst,
      receiptsInScope: receipts.receiptsInScope,
      excludedUserIds: receipts.excludedUserIds,
    );
    return _repository.readersOf(message.roomId, kept);
  }
}
