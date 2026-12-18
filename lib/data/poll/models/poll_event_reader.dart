import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/domain/poll/entities/poll_option.dart';
import 'package:twake_chat/domain/poll/entities/poll_response.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';
import 'package:twake_chat/domain/poll/policy/new_poll_rules.dart';

class PollEventReader {
  const PollEventReader();

  static const _newContentKey = 'm.new_content';
  static const _stableStartKey = 'm.poll';
  static const _stableSelectionsKey = 'm.selections';
  static const disclosedKinds = {
    'org.matrix.msc3381.poll.disclosed',
    'm.poll.disclosed',
    'm.disclosed',
  };

  PollStart? readStart(Event event) {
    if (!PollEventTypes.starts.contains(event.type)) return null;
    return _startOf(_startContentOf(event.content), event.senderId);
  }

  PollStart? readEdit(Event edit, String creatorId) {
    if (!PollEventTypes.starts.contains(edit.type)) return null;
    final newContent = _asMap(edit.content[_newContentKey]);
    return _startOf(
      newContent == null ? null : _startContentOf(newContent),
      creatorId,
    );
  }

  PollResponse? readResponse(Event event) {
    if (event.redacted || !PollEventTypes.responses.contains(event.type)) {
      return null;
    }
    return PollResponse(
      senderId: event.senderId,
      optionIds: _readAnswers(event.content).whereType<String>().toList(),
      sentAt: event.originServerTs,
    );
  }

  bool isEnd(Event event) => PollEventTypes.ends.contains(event.type);

  PollStart? _startOf(Map<String, Object?>? content, String creatorId) {
    if (content == null) return null;
    final options = _readOptions(content);
    final question = _readText(content['question']);
    if (question.isEmpty || options.isEmpty) return null;
    return PollStart(
      creatorId: creatorId,
      question: question,
      options: options,
      maxSelections: _readMaxSelections(content),
      isDisclosed: disclosedKinds.contains(content['kind']),
    );
  }

  Map<String, Object?>? _startContentOf(Map<String, Object?> content) =>
      _asMap(content[PollEventContent.startType]) ??
      _asMap(content[_stableStartKey]);

  List<Object?> _readAnswers(Map<String, Object?> content) {
    final unstable = _asMap(content[PollEventContent.responseType]);
    return _asList(
      unstable == null ? content[_stableSelectionsKey] : unstable['answers'],
    );
  }

  List<PollOption> _readOptions(Map<String, Object?> content) => [
    for (final answer in _asList(content['answers']).map(_asMap))
      if (answer != null && _readId(answer) != null)
        PollOption(id: _readId(answer)!, text: _readText(answer)),
  ].take(NewPollRules.maxOptions).toList();

  int _readMaxSelections(Map<String, Object?> content) {
    final maxSelections = content['max_selections'];
    return maxSelections is int && maxSelections > 0 ? maxSelections : 1;
  }

  String? _readId(Map<String, Object?> answer) {
    final id = answer['id'] ?? answer['m.id'];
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
