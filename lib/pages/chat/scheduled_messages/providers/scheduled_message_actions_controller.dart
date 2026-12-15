import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/cancel_scheduled_message_usecase.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/reschedule_message_usecase.provider.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/send_scheduled_message_now_usecase.provider.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/room_scheduled_messages_provider.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/states/scheduled_message_actions_state.dart';

part 'scheduled_message_actions_controller.g.dart';

@riverpod
class ScheduledMessageActionsController
    extends _$ScheduledMessageActionsController {
  @override
  ScheduledMessageActionsState build(String roomId) =>
      const ScheduledMessageActionsState();

  Future<ScheduledMessageActionResult> cancel(ScheduledMessage message) {
    final useCase = ref.read(cancelScheduledMessageUseCaseProvider);
    return _run(() => useCase.execute(message.id));
  }

  Future<ScheduledMessageActionResult> sendNow(ScheduledMessage message) {
    final useCase = ref.read(sendScheduledMessageNowUseCaseProvider);
    return _run(() => useCase.execute(message));
  }

  Future<ScheduledMessageActionResult> reschedule(
    ScheduledMessage message, {
    required DateTime sendAt,
    String? text,
  }) {
    final useCase = ref.read(rescheduleMessageUseCaseProvider);
    return _run(() => useCase.execute(message, sendAt: sendAt, text: text));
  }

  Future<ScheduledMessageActionResult> _run(
    Future<void> Function() action,
  ) async {
    if (state.isBusy) return ScheduledMessageActionResult.ignoredWhileBusy;
    _setBusy(isBusy: true);
    final link = ref.keepAlive();
    try {
      await action();
    } finally {
      try {
        await _readAgain();
      } finally {
        if (ref.mounted) _setBusy(isBusy: false);
        link.close();
      }
    }
    return ScheduledMessageActionResult.done;
  }

  void _setBusy({required bool isBusy}) =>
      state = state.copyWith(isBusy: isBusy);

  Future<void> _readAgain() async {
    if (!ref.mounted) return;
    final messages = roomScheduledMessagesProvider(roomId);
    if (!ref.exists(messages)) return;
    ref.read(messages.notifier).readAgain();
    try {
      await ref.read(messages.future);
    } on Exception {
      return;
    }
  }
}
