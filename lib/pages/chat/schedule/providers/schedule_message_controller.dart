import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/schedule_message_usecase.provider.dart';
import 'package:twake_chat/pages/chat/schedule/states/schedule_message_state.dart';

part 'schedule_message_controller.g.dart';

@riverpod
class ScheduleMessageController extends _$ScheduleMessageController {
  @override
  ScheduleMessageState build({
    required String accountId,
    required String roomId,
  }) => const ScheduleMessageState.idle();

  Future<void> schedule({
    required String text,
    required DateTime sendAt,
    String? replyToEventId,
  }) async {
    if (state is ScheduleMessageSending) {
      throw StateError('A message is already being scheduled');
    }
    final useCase = ref.read(scheduleMessageUseCaseProvider);
    final keepAlive = ref.keepAlive();
    state = ScheduleMessageState.sending(text: text);
    ScheduleMessageState outcome = const ScheduleMessageState.idle();
    try {
      await useCase.execute(
        roomId: roomId,
        text: text,
        sendAt: sendAt,
        replyToEventId: replyToEventId,
      );
      outcome = ScheduleMessageState.scheduled(text: text);
    } finally {
      if (ref.mounted) state = outcome;
      keepAlive.close();
    }
  }
}
