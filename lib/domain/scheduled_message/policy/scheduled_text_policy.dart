import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';

class ScheduledTextPolicy {
  const ScheduledTextPolicy(this._splitter);

  final MessageSplitter _splitter;

  static final _emoteCommand = RegExp('^/me ', caseSensitive: false);

  void check(String text) {
    if (text.replaceFirst(_emoteCommand, '').trim().isEmpty) {
      throw const ScheduledMessageTextEmpty();
    }
    if (_splitter.split(text).length > 1) {
      throw const ScheduledMessageTextTooLong();
    }
  }
}
