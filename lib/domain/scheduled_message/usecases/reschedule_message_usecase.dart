import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/policy/scheduled_text_policy.dart';
import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';

class RescheduleMessageUseCase {
  const RescheduleMessageUseCase({
    required ScheduledMessageSource source,
    required ScheduledTextPolicy policy,
  }) : _source = source,
       _policy = policy;

  final ScheduledMessageSource _source;
  final ScheduledTextPolicy _policy;

  Future<void> execute(
    ScheduledMessage message, {
    required DateTime sendAt,
    String? text,
  }) async {
    final editedText = text == message.text ? null : text;
    if (editedText != null) _policy.check(editedText);
    final newId = await _source.scheduleAgain(
      message,
      sendAt: sendAt,
      text: editedText,
    );
    try {
      await _source.cancel(message.id);
    } on ScheduledMessageException {
      await _cancelIfPossible(newId);
      rethrow;
    }
  }

  Future<void> _cancelIfPossible(String id) async {
    try {
      await _source.cancel(id);
    } on ScheduledMessageException {
      return;
    }
  }
}
