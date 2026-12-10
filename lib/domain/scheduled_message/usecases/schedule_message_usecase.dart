import 'package:twake_chat/domain/scheduled_message/policy/scheduled_text_policy.dart';
import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';

class ScheduleMessageUseCase {
  const ScheduleMessageUseCase({
    required ScheduledMessageSource source,
    required ScheduledTextPolicy policy,
  }) : _source = source,
       _policy = policy;

  final ScheduledMessageSource _source;
  final ScheduledTextPolicy _policy;

  Future<void> execute({
    required String roomId,
    required String text,
    required DateTime sendAt,
    String? replyToEventId,
  }) async {
    _policy.check(text);
    await _source.schedule(
      roomId: roomId,
      text: text,
      sendAt: sendAt,
      replyToEventId: replyToEventId,
    );
  }
}
