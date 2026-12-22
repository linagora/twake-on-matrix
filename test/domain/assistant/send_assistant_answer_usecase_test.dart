import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_answer_source.dart';
import 'package:twake_chat/domain/assistant/usecases/send_assistant_answer_usecase.dart';

class _Source implements AssistantAnswerSource {
  final sent = <(String, String, String)>[];

  @override
  Future<({Future<void> sent})> send({
    required String roomId,
    required String text,
    required String transactionId,
  }) async {
    sent.add((roomId, text, transactionId));
    return (sent: Future<void>.value());
  }
}

void main() {
  test('every answer to one question has the same transaction id', () async {
    final source = _Source();
    final useCase = SendAssistantAnswerUseCase(source);

    for (final (question, text) in [
      (r'$q1', 'yes'),
      (r'$q1', 'no'),
      (r'$q2', 'yes'),
    ]) {
      await useCase.execute(
        roomId: '!room:example.com',
        questionEventId: question,
        text: text,
      );
    }

    expect(source.sent, [
      ('!room:example.com', 'yes', r'assistant-answer-$q1'),
      ('!room:example.com', 'no', r'assistant-answer-$q1'),
      ('!room:example.com', 'yes', r'assistant-answer-$q2'),
    ]);
  });
}
