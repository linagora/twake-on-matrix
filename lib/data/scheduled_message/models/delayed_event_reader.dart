import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';

class DelayedEventReader {
  const DelayedEventReader();

  static const _latestMillis = 8640000000000000;

  ScheduledMessage? read(Object? json, {required String roomId}) {
    if (json is! Map<String, Object?>) return null;
    final id = json['delay_id'];
    final content = json['content'];
    final delay = json['delay_ms'] ?? json['delay'];
    final since = json['delayed_since_ts'] ?? json['running_since'];
    if (id is! String || id.isEmpty) return null;
    if (json['room_id'] != roomId || json['type'] != EventTypes.Message) {
      return null;
    }
    if (json.containsKey('state_key') || content is! Map<String, Object?>) {
      return null;
    }
    if (delay is! int || since is! int) return null;
    if (delay < 0 || since < 0 || since > _latestMillis - delay) return null;
    final text = _textOf(content);
    if (text == null) return null;
    return ScheduledMessage(
      id: id,
      roomId: roomId,
      text: text,
      sendAt: DateTime.fromMillisecondsSinceEpoch(since + delay, isUtc: true),
      content: content,
    );
  }

  String? _textOf(Map<String, Object?> content) {
    final body = content['body'];
    if (body is! String) return null;
    return switch (content['msgtype']) {
      MessageTypes.Text => body,
      MessageTypes.Emote => '/me $body',
      _ => null,
    };
  }
}
