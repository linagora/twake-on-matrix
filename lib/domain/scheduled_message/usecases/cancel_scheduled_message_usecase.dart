import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';

class CancelScheduledMessageUseCase {
  const CancelScheduledMessageUseCase({required ScheduledMessageSource source})
    : _source = source;

  final ScheduledMessageSource _source;

  Future<void> execute(String id) => _source.cancel(id);
}
