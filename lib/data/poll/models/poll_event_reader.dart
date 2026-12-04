import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/poll/entities/poll_option.dart';
import 'package:twake_chat/domain/poll/entities/poll_response.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';

class PollEventReader {
  const PollEventReader();

  static const maxOptions = 20;
  static const undisclosedKinds = {
    'org.matrix.msc3381.poll.undisclosed',
    'm.poll.undisclosed',
  };

  PollStart? readStart(Event event) {
    if (event.type != PollEventContent.startType) return null;
    final content = _asMap(event.content[PollEventContent.startType]);
    if (content == null) return null;
    final options = _readOptions(content);
    final question = _readText(content['question']);
    if (question.isEmpty || options.isEmpty) return null;
    return PollStart(
      creatorId: event.senderId,
      question: question,
      options: options,
      maxSelections: _readMaxSelections(content),
      isDisclosed: !undisclosedKinds.contains(content['kind']),
    );
  }

  PollResponse? readResponse(Event event) {
    if (event.type != PollEventContent.responseType) return null;
    final content = _asMap(event.content[PollEventContent.responseType]);
    if (content == null) return null;
    return PollResponse(
      senderId: event.senderId,
      optionIds: _asList(content['answers']).whereType<String>().toList(),
      sentAt: event.originServerTs,
    );
  }

  bool isEnd(Event event) =>
      event.type == PollEventContent.endType &&
      event.content[PollEventContent.endType] is Map;

  List<PollOption> _readOptions(Map<String, Object?> content) => [
    for (final answer in _asList(content['answers']).map(_asMap))
      if (answer != null && _readId(answer) != null)
        PollOption(id: _readId(answer)!, text: _readText(answer)),
  ].take(maxOptions).toList();

  int _readMaxSelections(Map<String, Object?> content) {
    final maxSelections = content['max_selections'];
    return maxSelections is int && maxSelections > 0 ? maxSelections : 1;
  }

  String? _readId(Map<String, Object?> answer) {
    final id = answer['id'];
    return id is String && id.isNotEmpty ? id : null;
  }

  String _readText(Object? value) {
    if (value is String) return value;
    final map = _asMap(value);
    if (map == null) return '';
    final unstable = map[PollEventContent.mTextJsonKey];
    if (unstable is String) return unstable;
    final stable = _asList(map['m.text']).map(_asMap).firstOrNull;
    final stableBody = stable?['body'];
    if (stableBody is String) return stableBody;
    final body = map['body'];
    return body is String ? body : '';
  }

  Map<String, Object?>? _asMap(Object? value) =>
      value is Map ? Map<String, Object?>.from(value) : null;

  List<Object?> _asList(Object? value) =>
      value is List ? List<Object?>.from(value) : const [];
}
