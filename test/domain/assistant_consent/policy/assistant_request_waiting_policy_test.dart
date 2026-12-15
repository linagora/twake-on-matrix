import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/policy/assistant_request_waiting_policy.dart';

void main() {
  const policy = AssistantRequestWaitingPolicy();
  const asker = '@asker:example.com';
  const me = '@me:example.com';
  const assistant = '@hermes_asker:example.com';
  final askedAt = DateTime.fromMillisecondsSinceEpoch(2000);
  final request = AssistantRequest(
    assistantId: assistant,
    requesterId: asker,
    at: askedAt,
  );

  AssistantAnswer answer({
    String userId = me,
    String assistantId = assistant,
    required int at,
    bool accepted = true,
  }) => AssistantAnswer(
    assistantId: assistantId,
    userId: userId,
    accepted: accepted,
    at: DateTime.fromMillisecondsSinceEpoch(at),
  );

  test('a standing request of another member waits for me', () {
    expect(
      policy.requestsWaitingFor(AssistantConsent(requests: [request]), me),
      [request],
    );
  });

  test('my own request does not wait for me', () {
    expect(
      policy.requestsWaitingFor(AssistantConsent(requests: [request]), asker),
      isEmpty,
    );
  });

  test('the assistant itself is not asked', () {
    expect(
      policy.requestsWaitingFor(
        AssistantConsent(requests: [request]),
        assistant,
      ),
      isEmpty,
    );
  });

  for (final accepted in [true, false]) {
    test('an answer after the request ends the wait (accepted: $accepted)', () {
      expect(
        policy.requestsWaitingFor(
          AssistantConsent(
            requests: [request],
            answers: [answer(at: 3000, accepted: accepted)],
          ),
          me,
        ),
        isEmpty,
      );
    });
  }

  test('an answer older than the request does not count', () {
    expect(
      policy.requestsWaitingFor(
        AssistantConsent(requests: [request], answers: [answer(at: 1000)]),
        me,
      ),
      [request],
    );
  });

  test(
    'another member answer or an answer to another assistant does not count',
    () {
      expect(
        policy.requestsWaitingFor(
          AssistantConsent(
            requests: [request],
            answers: [
              answer(userId: '@other:example.com', at: 3000),
              answer(assistantId: '@hermes_other:example.com', at: 3000),
            ],
          ),
          me,
        ),
        [request],
      );
    },
  );

  test('no request, nothing waits', () {
    expect(policy.requestsWaitingFor(const AssistantConsent(), me), isEmpty);
  });
}
