import 'package:twake_chat/domain/assistant/sources/assistant_answer_source.dart';

class SendAssistantAnswerUseCase {
  const SendAssistantAnswerUseCase(this._source);

  final AssistantAnswerSource _source;

  Future<({Future<void> sent})> execute({
    required String roomId,
    required String questionEventId,
    required String text,
  }) => _source.send(
    roomId: roomId,
    text: text,
    transactionId: 'assistant-answer-$questionEventId',
  );
}
