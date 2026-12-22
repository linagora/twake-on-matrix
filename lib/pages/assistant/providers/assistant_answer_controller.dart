import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/usecases/send_assistant_answer_usecase.provider.dart';
import 'package:twake_chat/pages/assistant/states/assistant_answer_state.dart';
import 'package:twake_chat/providers/room_send_queue_service_provider.dart';

part 'assistant_answer_controller.g.dart';

@riverpod
class AssistantAnswerController extends _$AssistantAnswerController {
  @override
  AssistantAnswerState build({
    required String userId,
    required String roomId,
    required String questionEventId,
  }) => const AssistantAnswerState.ready();

  Future<void> answer(String text) async {
    if (state is AssistantAnswerReady) await _send(text);
  }

  Future<void> retry() async {
    if (state case AssistantAnswerFailed(:final text)) await _send(text);
  }

  Future<void> _send(String text) async {
    ref.keepAlive();
    state = const AssistantAnswerState.sending();
    final useCase = ref.read(sendAssistantAnswerUseCaseProvider(userId));
    try {
      // The room's next send starts once the answer shows, not once it is sent.
      final sending = await ref
          .read(roomSendQueueServiceProvider)
          .enqueue(
            roomId,
            () => useCase.execute(
              roomId: roomId,
              questionEventId: questionEventId,
              text: text,
            ),
          );
      await sending.sent;
    } on AssistantAnswerNotSent {
      if (ref.mounted) state = AssistantAnswerState.failed(text: text);
    }
  }
}
