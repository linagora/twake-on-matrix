import 'package:freezed_annotation/freezed_annotation.dart';

part 'scheduled_message_actions_state.freezed.dart';

@freezed
abstract class ScheduledMessageActionsState
    with _$ScheduledMessageActionsState {
  const factory ScheduledMessageActionsState({@Default(false) bool isBusy}) =
      _ScheduledMessageActionsState;
}

enum ScheduledMessageActionResult { done, ignoredWhileBusy }
