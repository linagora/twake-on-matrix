import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/schedule_message_usecase.provider.dart';
import 'package:twake_chat/pages/chat/schedule/states/schedule_message_state.dart';

part 'schedule_message_controller.g.dart';

@riverpod
class ScheduleMessageController extends _$ScheduleMessageController {
  KeepAliveLink? _unreadFailure;

  @override
  ScheduleMessageState build({
    required String accountId,
    required String roomId,
  }) => const ScheduleMessageState.idle();

  Future<bool> schedule({
    required String text,
    required DateTime sendAt,
    String? replyToEventId,
  }) async {
    if (state is ScheduleMessageSending) {
      throw StateError('A message is already being scheduled');
    }
    final useCase = ref.read(scheduleMessageUseCaseProvider);
    final keepAlive = ref.keepAlive();
    _forgetFailure();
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
    } on ScheduledMessageException catch (error) {
      outcome = ScheduleMessageState.failed(text: text, error: error);
    } finally {
      _settle(outcome, keepAlive);
    }
    return outcome is ScheduleMessageScheduled;
  }

  void acknowledgeFailure() {
    if (state is! ScheduleMessageFailed) return;
    state = const ScheduleMessageState.idle();
    _forgetFailure();
  }

  void _settle(ScheduleMessageState outcome, KeepAliveLink keepAlive) {
    if (!ref.mounted) return;
    if (outcome is ScheduleMessageFailed) {
      _unreadFailure = keepAlive;
    } else {
      keepAlive.close();
    }
    state = outcome;
    if (outcome is ScheduleMessageScheduled) {
      state = const ScheduleMessageState.idle();
    }
  }

  void _forgetFailure() {
    _unreadFailure?.close();
    _unreadFailure = null;
  }
}
