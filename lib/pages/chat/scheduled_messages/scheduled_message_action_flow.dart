import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/schedule/schedule_message_picker.dart';
import 'package:twake_chat/pages/chat/schedule/scheduled_message_error_text.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/scheduled_message_actions_controller.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/scheduled_message_action.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/states/scheduled_message_actions_state.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_message_edit_dialog.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_message_menu.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class ScheduledMessageActionFlow {
  const ScheduledMessageActionFlow({
    required this.ref,
    required this.roomId,
    required this.isEncrypted,
    required this.isActiveAccount,
    required this.clock,
  });

  final WidgetRef ref;
  final String roomId;
  final bool Function() isEncrypted;
  final bool Function() isActiveAccount;
  final DateTime Function() clock;

  Future<void> open(BuildContext context, ScheduledMessage message) async {
    final action = await Navigator.of(context).push(
      HeroDialogRoute<ScheduledMessageAction>(
        builder: (context) => ScheduledMessageMenu(
          message: message,
          isEncrypted: isEncrypted(),
          isBusy: ref
              .read(scheduledMessageActionsControllerProvider(roomId))
              .isBusy,
        ),
      ),
    );
    if (action == null || !_isStillActive(context)) return;
    try {
      final result = await _perform(context, action, message);
      if (!context.mounted) return;
      if (_resultText(L10n.of(context)!, result) case final text?) {
        TwakeSnackBar.showError(context, text);
      }
    } on ScheduledMessageException catch (error) {
      if (!context.mounted) return;
      TwakeSnackBar.showError(context, _failure(L10n.of(context)!, error));
    }
  }

  bool _isStillActive(BuildContext context) =>
      context.mounted && isActiveAccount();

  Future<ScheduledMessageActionResult> _perform(
    BuildContext context,
    ScheduledMessageAction action,
    ScheduledMessage message,
  ) async {
    final actions = ref.read(
      scheduledMessageActionsControllerProvider(roomId).notifier,
    );
    switch (action) {
      case ScheduledMessageAction.edit:
        await _edit(context, actions, message);
        return ScheduledMessageActionResult.done;
      case ScheduledMessageAction.changeTime:
        final sendAt = await ScheduleMessagePicker(
          clock: clock,
        ).pick(context, current: message.sendAt);
        if (sendAt == null || !_isStillActive(context)) {
          return ScheduledMessageActionResult.done;
        }
        return actions.reschedule(message, sendAt: sendAt);
      case ScheduledMessageAction.sendNow:
        return actions.sendNow(message);
      case ScheduledMessageAction.cancel:
        return actions.cancel(message);
    }
  }

  String? _resultText(L10n l10n, ScheduledMessageActionResult result) =>
      switch (result) {
        ScheduledMessageActionResult.done => null,
        ScheduledMessageActionResult.ignoredWhileBusy =>
          l10n.scheduleErrorGeneric,
      };

  Future<void> _edit(
    BuildContext context,
    ScheduledMessageActionsController actions,
    ScheduledMessage message,
  ) {
    final l10n = L10n.of(context)!;
    return showDialog<void>(
      context: context,
      builder: (context) => ScheduledMessageEditDialog(
        initialText: message.text,
        onSave: (text) async {
          if (text == message.text) return null;
          if (!isActiveAccount()) return l10n.scheduleErrorGeneric;
          try {
            final result = await actions.reschedule(
              message,
              sendAt: message.sendAt,
              text: text,
            );
            return _resultText(l10n, result);
          } on ScheduledMessageTimeInPast {
            return l10n.scheduledAlreadyGone;
          } on ScheduledMessageException catch (error) {
            return _failure(l10n, error);
          }
        },
      ),
    );
  }

  String _failure(L10n l10n, ScheduledMessageException error) =>
      switch (error) {
        ScheduledMessageNotFound() => l10n.scheduledAlreadyGone,
        ScheduledMessageRequestFailed() => l10n.scheduledActionFailed,
        ScheduledMessagesUnsupported() ||
        ScheduledMessageRoomNotFound() ||
        ScheduledMessageRoomEncrypted() ||
        ScheduledMessageTextEmpty() ||
        ScheduledMessageTextTooLong() ||
        ScheduledMessageCommandNotSupported() ||
        ScheduledMessageThreadNotSupported() ||
        ScheduledMessageTimeInPast() ||
        ScheduledMessageDelayTooLong() ||
        ScheduledMessageLimitReached() => const ScheduledMessageErrorText().of(
          l10n,
          error,
        ),
      };
}
