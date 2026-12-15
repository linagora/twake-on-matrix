import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';

class AnswerAssistantRequestUseCase {
  const AnswerAssistantRequestUseCase(this._source);

  final AssistantConsentSource _source;

  Future<void> execute({
    required String userId,
    required String roomId,
    required String assistantId,
    required bool accepted,
  }) => _source.saveAnswer(
    userId: userId,
    roomId: roomId,
    assistantId: assistantId,
    accepted: accepted,
  );
}
