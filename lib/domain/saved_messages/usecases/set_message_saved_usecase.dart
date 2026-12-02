import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/policy/saved_messages_policy.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';

class SetMessageSavedUseCase {
  const SetMessageSavedUseCase(
    this._repository, {
    required DateTime Function() now,
    SavedMessagesPolicy policy = const SavedMessagesPolicy(),
  }) : _now = now,
       _policy = policy;

  final SavedMessagesRepository _repository;
  final DateTime Function() _now;
  final SavedMessagesPolicy _policy;

  Future<void> execute({
    required String roomId,
    required String eventId,
    required bool isSaved,
  }) => _repository.updateSavedMessages(
    (latest) => _policy.withSaved(
      latest,
      SavedMessageRef(roomId: roomId, eventId: eventId, savedAt: _now()),
      isSaved: isSaved,
    ),
  );
}
