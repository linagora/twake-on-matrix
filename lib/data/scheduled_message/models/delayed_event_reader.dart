import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';

class DelayedEventReader {
  const DelayedEventReader();

  static const _latestMillis = 8640000000000000;

  ScheduledMessage? read(Object? json, {required String roomId}) {
    if (json is! Map<String, Object?>) return null;
    final id = json['delay_id'];
    final content = json['content'];
    if (id is! String || id.isEmpty) return null;
    if (!_isRoomMessage(json, roomId)) return null;
    if (content is! Map<String, Object?>) return null;
    final sendAt = _sendAtOf(json);
    final text = _textOf(content);
    if (sendAt == null || text == null) return null;
    return ScheduledMessage(
      id: id,
      roomId: roomId,
      text: text,
      sendAt: sendAt,
      content: content,
    );
  }

  bool _isRoomMessage(Map<String, Object?> json, String roomId) {
    if (json.containsKey('state_key')) return false;
    if (json['room_id'] != roomId) return false;
    return json['type'] == EventTypes.Message;
  }

  DateTime? _sendAtOf(Map<String, Object?> json) {
    final delay = json['delay_ms'] ?? json['delay'];
    final since = json['delayed_since_ts'] ?? json['running_since'];
    if (delay is! int || since is! int) return null;
    if (delay < 0 || since < 0) return null;
    if (since > _latestMillis - delay) return null;
    return DateTime.fromMillisecondsSinceEpoch(since + delay, isUtc: true);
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
