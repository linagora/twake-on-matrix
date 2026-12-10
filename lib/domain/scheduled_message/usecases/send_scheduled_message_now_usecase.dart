import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';

class SendScheduledMessageNowUseCase {
  const SendScheduledMessageNowUseCase({required ScheduledMessageSource source})
    : _source = source;

  final ScheduledMessageSource _source;

  Future<void> execute(ScheduledMessage message) => _source.sendNow(message);
}
