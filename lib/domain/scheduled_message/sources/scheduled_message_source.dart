import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';

abstract interface class ScheduledMessageSource {
  Future<bool> isSupported();

  Future<List<ScheduledMessage>> list(String roomId);

  Future<String> schedule({
    required String roomId,
    required String text,
    required DateTime sendAt,
    String? replyToEventId,
  });

  Future<String> scheduleAgain(
    ScheduledMessage message, {
    required DateTime sendAt,
    String? text,
  });

  Future<void> cancel(String id);

  Future<void> sendNow(ScheduledMessage message);
}
