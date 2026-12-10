import 'package:matrix/matrix.dart';

mixin RetryTextMessageMixin {
  Future<void> retryTextMessage(Event event) async {
    if (event.status != EventStatus.error) {
      Logs().w('RetryTextMessageMixin: Event is not in error state');
      return;
    }

    if (event.messageType != MessageTypes.Text) {
      Logs().w('RetryTextMessageMixin: Event is not a text message');
      return;
    }

    try {
      final eventId = await event.room.sendEvent(
        event.content,
        type: event.type,
        txid: event.transactionId ?? event.eventId,
      );
      if (eventId == null) {
        throw StateError('Sent event return null id');
      }

      Logs().i('RetryTextMessageMixin: Text message retry successful');
    } catch (e) {
      Logs().e('RetryTextMessageMixin: Failed to retry text message', e);
      rethrow;
    }
  }
}
