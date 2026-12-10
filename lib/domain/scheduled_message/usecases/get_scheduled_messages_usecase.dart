import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';

class GetScheduledMessagesUseCase {
  const GetScheduledMessagesUseCase({required ScheduledMessageSource source})
    : _source = source;

  final ScheduledMessageSource _source;

  Future<List<ScheduledMessage>> execute(String roomId) => _source.list(roomId);
}
