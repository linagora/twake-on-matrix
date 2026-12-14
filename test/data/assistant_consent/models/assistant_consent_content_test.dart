import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/assistant_consent/models/assistant_consent_content.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';

void main() {
  const content = AssistantConsentContent();
  const asker = '@asker:example.com';
  const me = '@me:example.com';
  const assistant = '@hermes_asker:example.com';
  const otherAssistant = '@hermes_other:example.com';
  final sentAt = DateTime.fromMillisecondsSinceEpoch(2000);

  group('requestOf', () {
    test('reads a standing request keyed by its sender', () {
      expect(
        content.requestOf(
          senderId: asker,
          stateKey: asker,
          content: {'assistant_id': assistant, 'requested': true, 'ts': 1},
          sentAt: sentAt,
        ),
        AssistantRequest(
          assistantId: assistant,
          requesterId: asker,
          at: sentAt,
        ),
      );
    });

    test('ignores a withdrawn request', () {
      expect(
        content.requestOf(
          senderId: asker,
          stateKey: asker,
          content: {'assistant_id': assistant, 'requested': false},
          sentAt: sentAt,
        ),
        isNull,
      );
    });

    test('ignores a request written under another member key', () {
      expect(
        content.requestOf(
          senderId: asker,
          stateKey: me,
          content: {'assistant_id': assistant, 'requested': true},
          sentAt: sentAt,
        ),
        isNull,
      );
    });

    test('ignores a request without an assistant id', () {
      expect(
        content.requestOf(
          senderId: asker,
          stateKey: asker,
          content: {'requested': true},
          sentAt: sentAt,
        ),
        isNull,
      );
    });
  });

  group('answersOf', () {
    test(
      'reads every entry of answers, dated by its ts capped at the event',
      () {
        expect(
          content.answersOf(
            senderId: me,
            stateKey: me,
            content: {
              'answers': {
                assistant: {'accepted': true},
                otherAssistant: {'accepted': false, 'ts': 1000},
                '@hermes_late:example.com': {'accepted': true, 'ts': 9000},
              },
              'assistant_id': assistant,
              'accepted': true,
              'ts': 2000,
            },
            sentAt: sentAt,
          ),
          [
            AssistantAnswer(
              assistantId: assistant,
              userId: me,
              accepted: true,
              at: sentAt,
            ),
            AssistantAnswer(
              assistantId: otherAssistant,
              userId: me,
              accepted: false,
              at: DateTime.fromMillisecondsSinceEpoch(1000),
            ),
            AssistantAnswer(
              assistantId: '@hermes_late:example.com',
              userId: me,
              accepted: true,
              at: sentAt,
            ),
          ],
        );
      },
    );

    test('reads the older flat format as one answer', () {
      expect(
        content.answersOf(
          senderId: me,
          stateKey: me,
          content: {'assistant_id': assistant, 'accepted': false, 'ts': 5},
          sentAt: sentAt,
        ),
        [
          AssistantAnswer(
            assistantId: assistant,
            userId: me,
            accepted: false,
            at: sentAt,
          ),
        ],
      );
    });

    test('ignores an answer written under another member key', () {
      expect(
        content.answersOf(
          senderId: asker,
          stateKey: me,
          content: {'assistant_id': assistant, 'accepted': true},
          sentAt: sentAt,
        ),
        isEmpty,
      );
    });

    test('skips an entry without a boolean accepted', () {
      expect(
        content.answersOf(
          senderId: me,
          stateKey: me,
          content: {
            'answers': {
              assistant: {'accepted': 'yes'},
            },
          },
          sentAt: sentAt,
        ),
        isEmpty,
      );
    });
  });

  group('answerContent', () {
    test(
      'merges the new answer and keeps the other answers with their date',
      () {
        expect(
          content.answerContent(
            previous: [
              AssistantAnswer(
                assistantId: otherAssistant,
                userId: me,
                accepted: true,
                at: DateTime.fromMillisecondsSinceEpoch(1000),
              ),
              AssistantAnswer(
                assistantId: assistant,
                userId: me,
                accepted: true,
                at: DateTime.fromMillisecondsSinceEpoch(1500),
              ),
            ],
            assistantId: assistant,
            accepted: false,
            now: DateTime.fromMillisecondsSinceEpoch(3000),
          ),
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
      expect(
        content.answerContent(
          previous: const [],
          assistantId: assistant,
          accepted: true,
          now: DateTime.fromMillisecondsSinceEpoch(3000),
        ),
        {
          'answers': {
            assistant: {'accepted': true},
          },
          'assistant_id': assistant,
          'accepted': true,
          'ts': 3000,
        },
      );
    });
  });
}
