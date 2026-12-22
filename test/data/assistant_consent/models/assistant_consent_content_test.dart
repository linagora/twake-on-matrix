import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/assistant_consent/models/assistant_consent_content.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';

void main() {
  const content = AssistantConsentContent();
  const asker = '@asker:example.com';
  const me = '@me:example.com';
  const assistant = '@hermes_asker:example.com';
  const otherAssistant = '@hermes_other:example.com';
  const lateAssistant = '@hermes_late:example.com';
  final sentAt = DateTime.fromMillisecondsSinceEpoch(2000);

  DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

  AssistantRequest? requestFrom(
    Map<String, Object?> body, {
    String stateKey = asker,
  }) => content.requestOf(
    senderId: asker,
    stateKey: stateKey,
    content: body,
    sentAt: sentAt,
  );

  List<AssistantAnswer> answersFrom(
    Map<String, Object?> body, {
    String sender = me,
    String stateKey = me,
  }) => content.answersOf(
    senderId: sender,
    stateKey: stateKey,
    content: body,
    sentAt: sentAt,
  );

  AssistantAnswer mine(String assistantId, bool accepted, DateTime when) =>
      AssistantAnswer(
        assistantId: assistantId,
        userId: me,
        accepted: accepted,
        at: when,
      );

  Map<String, Object?> written(List<AssistantAnswer> previous, bool accepted) =>
      content.answerContent(
        previous: previous,
        assistantId: assistant,
        accepted: accepted,
        now: at(3000),
      );

  group('requestOf', () {
    test('reads a standing request keyed by its sender', () {
      expect(
        requestFrom({'assistant_id': assistant, 'requested': true, 'ts': 1}),
        AssistantRequest(
          assistantId: assistant,
          requesterId: asker,
          at: sentAt,
        ),
      );
    });

    test('ignores a withdrawn request', () {
      expect(
        requestFrom({'assistant_id': assistant, 'requested': false}),
        isNull,
      );
    });

    test('ignores a request written under another member key', () {
      expect(
        requestFrom({
          'assistant_id': assistant,
          'requested': true,
        }, stateKey: me),
        isNull,
      );
    });

    test('ignores a request without an assistant id', () {
      expect(requestFrom({'requested': true}), isNull);
    });
  });

  group('answersOf', () {
    test('reads every entry, dated by its ts capped at the event', () {
      expect(
        answersFrom({
          'answers': {
            assistant: {'accepted': true},
            otherAssistant: {'accepted': false, 'ts': 1000},
            lateAssistant: {'accepted': true, 'ts': 9000},
          },
          'assistant_id': assistant,
          'accepted': true,
          'ts': 2000,
        }),
        [
          mine(assistant, true, sentAt),
          mine(otherAssistant, false, at(1000)),
          mine(lateAssistant, true, sentAt),
        ],
      );
    });

    test('reads the older flat format as one answer', () {
      expect(
        answersFrom({'assistant_id': assistant, 'accepted': false, 'ts': 5}),
        [mine(assistant, false, sentAt)],
      );
    });

    for (final (name, body) in [
      ('without accepted', <String, Object?>{'assistant_id': assistant}),
      (
        'with a non boolean accepted',
        <String, Object?>{'assistant_id': assistant, 'accepted': 'yes'},
      ),
      ('without an assistant id', <String, Object?>{'accepted': true}),
    ]) {
      test('ignores a flat answer $name', () {
        expect(answersFrom(body), isEmpty);
      });
    }

    test('ignores an answer written under another member key', () {
      expect(
        answersFrom({
          'assistant_id': assistant,
          'accepted': true,
        }, sender: asker),
        isEmpty,
      );
    });

    test('dates an entry with a ts before the epoch by the event', () {
      expect(
        answersFrom({
          'answers': {
            assistant: {'accepted': true, 'ts': -9007199254740991},
            otherAssistant: {'accepted': false, 'ts': -1},
          },
        }),
        [mine(assistant, true, sentAt), mine(otherAssistant, false, sentAt)],
      );
    });

    test('skips an entry without a boolean accepted', () {
      expect(
        answersFrom({
          'answers': {
            assistant: {'accepted': 'yes'},
          },
        }),
        isEmpty,
      );
    });
  });

  group('answersOfStateEvent', () {
    Map<String, Object?> consentEvent({required Object? ts}) => {
      'type': 'app.twake.chat.assistant_consent',
      'sender': me,
      'state_key': me,
      'origin_server_ts': ts,
      'content': {
        'answers': {
          assistant: {'accepted': true},
        },
      },
    };

    test('reads the answers of a full state event, dated by the event', () {
      expect(content.answersOfStateEvent(consentEvent(ts: 2000)), [
        mine(assistant, true, sentAt),
      ]);
    });

    for (final (name, ts) in [
      ('before the epoch', -1),
      ('after the last valid date', 8640000000000001),
    ]) {
      test('returns null for an event time $name', () {
        expect(content.answersOfStateEvent(consentEvent(ts: ts)), isNull);
      });
    }

    for (final (field, value) in [
      ('sender', null),
      ('state_key', 7),
      ('content', 'answers'),
      ('content', <Object?, Object?>{}),
      ('origin_server_ts', '2000'),
    ]) {
      test('returns null when $field is $value', () {
        expect(
          content.answersOfStateEvent({
            ...consentEvent(ts: 2000),
            field: value,
          }),
          isNull,
        );
      });
    }
  });

  group('answerContent', () {
    test(
      'merges the new answer and keeps the other answers with their date',
      () {
        expect(
          written([
            mine(otherAssistant, true, at(1000)),
            mine(assistant, true, at(1500)),
          ], false),
          {
            'answers': {
              otherAssistant: {'accepted': true, 'ts': 1000},
              assistant: {'accepted': false},
            },
            'assistant_id': assistant,
            'accepted': false,
            'ts': 3000,
          },
        );
      },
    );

    test('writes a first answer with the flat fields', () {
      expect(written(const [], true), {
        'answers': {
          assistant: {'accepted': true},
        },
        'assistant_id': assistant,
        'accepted': true,
        'ts': 3000,
      });
    });
  });
}
