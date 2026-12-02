import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';

class SavedMessagesPolicy {
  const SavedMessagesPolicy();

  static const int maxSaved = 200;

  List<SavedMessageRef> withSaved(
    List<SavedMessageRef> refs,
    SavedMessageRef message, {
    required bool isSaved,
  }) {
    final others = refs.where(
      (ref) => !ref.isMessage(roomId: message.roomId, eventId: message.eventId),
    );
    return [if (isSaved) message, ...others].take(maxSaved).toList();
  }
}
