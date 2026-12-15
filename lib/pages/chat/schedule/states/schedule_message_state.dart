import 'package:freezed_annotation/freezed_annotation.dart';

part 'schedule_message_state.freezed.dart';

@freezed
sealed class ScheduleMessageState with _$ScheduleMessageState {
  const factory ScheduleMessageState.idle() = ScheduleMessageIdle;

  const factory ScheduleMessageState.sending({required String text}) =
      ScheduleMessageSending;

  const factory ScheduleMessageState.scheduled({required String text}) =
      ScheduleMessageScheduled;
}
