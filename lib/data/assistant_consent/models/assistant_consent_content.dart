import 'dart:math';

import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';

class AssistantConsentContent {
  const AssistantConsentContent();

  static const requestType = 'app.twake.chat.assistant_request';
  static const consentType = 'app.twake.chat.assistant_consent';
  static const stateTypes = {requestType, consentType};
  static const _maxEpochMillis = 8640000000000000;

  AssistantRequest? requestOf({
    required String senderId,
    required String? stateKey,
    required Map<String, Object?> content,
    required DateTime sentAt,
  }) {
    final assistantId = content['assistant_id'];
    if (stateKey != senderId || assistantId is! String) return null;
    if (content['requested'] != true) return null;
    return AssistantRequest(
      assistantId: assistantId,
      requesterId: senderId,
      at: sentAt,
    );
  }

  List<AssistantAnswer> answersOf({
    required String senderId,
    required String? stateKey,
    required Map<String, Object?> content,
    required DateTime sentAt,
  }) {
    if (stateKey != senderId) return const [];
    final answers = content['answers'];
    return answers is Map
        ? _entriesOf(answers, senderId, sentAt)
        : _flatAnswerOf(content, senderId, sentAt);
  }

  List<AssistantAnswer>? answersOfStateEvent(Map<String, Object?> event) {
    if (event case {
      'sender': final String senderId,
      'state_key': final String stateKey,
      'content': final Map<String, Object?> content,
      'origin_server_ts': final int ts,
    } when _isEpochMillis(ts)) {
      return answersOf(
        senderId: senderId,
        stateKey: stateKey,
        content: content,
        sentAt: DateTime.fromMillisecondsSinceEpoch(ts),
      );
    }
    return null;
  }

  List<AssistantAnswer> _entriesOf(
    Map<Object?, Object?> answers,
    String senderId,
    DateTime sentAt,
  ) => [
    for (final MapEntry(:key, :value) in answers.entries)
      if (key is String && _isAnswerEntry(value))
        AssistantAnswer(
          assistantId: key,
          userId: senderId,
          accepted: (value as Map)['accepted'] as bool,
          at: _answeredAt(value['ts'], sentAt),
        ),
  ];

  bool _isAnswerEntry(Object? entry) =>
      entry is Map && entry['accepted'] is bool;

  List<AssistantAnswer> _flatAnswerOf(
    Map<String, Object?> content,
    String senderId,
    DateTime sentAt,
  ) {
    final assistantId = content['assistant_id'];
    final accepted = content['accepted'];
    if (assistantId is! String || accepted is! bool) return const [];
    return [
      AssistantAnswer(
        assistantId: assistantId,
        userId: senderId,
        accepted: accepted,
        at: sentAt,
      ),
    ];
  }

  Map<String, Object?> answerContent({
    required List<AssistantAnswer> previous,
    required String assistantId,
    required bool accepted,
    required DateTime now,
  }) => {
    'answers': {
      for (final answer in previous)
        answer.assistantId: {
          'accepted': answer.accepted,
          'ts': answer.at.millisecondsSinceEpoch,
        },
      assistantId: {'accepted': accepted},
    },
    'assistant_id': assistantId,
    'accepted': accepted,
    'ts': now.millisecondsSinceEpoch,
  };

  DateTime _answeredAt(Object? ts, DateTime sentAt) =>
      ts is int && _isEpochMillis(ts)
      ? DateTime.fromMillisecondsSinceEpoch(
          min(ts, sentAt.millisecondsSinceEpoch),
        )
      : sentAt;

  bool _isEpochMillis(int ts) => ts >= 0 && ts <= _maxEpochMillis;
}
