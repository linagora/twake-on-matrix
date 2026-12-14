import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';

class AnswerAssistantRequestUseCase {
  const AnswerAssistantRequestUseCase(this._source);

  final AssistantConsentSource _source;

  Future<void> execute({
    required String userId,
    required String roomId,
    required AssistantRequest request,
    required bool accepted,
  }) => _source.saveAnswer(
    userId: userId,
    roomId: roomId,
    assistantId: request.assistantId,
    accepted: accepted,
  );
}
