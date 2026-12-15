import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/schedule/schedule_message_picker.dart';
import 'package:twake_chat/pages/chat/schedule/scheduled_message_error_text.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/scheduled_message_actions_controller.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/states/scheduled_message_action.dart';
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
    final isBusy = ref
        .read(scheduledMessageActionsControllerProvider(roomId))
        .isBusy;
    final action = await Navigator.of(context).push(
      HeroDialogRoute<ScheduledMessageAction>(
        builder: (context) => ScheduledMessageMenu(
          message: message,
          isEncrypted: isEncrypted(),
          isBusy: isBusy,
        ),
      ),
    );
    if (action == null || !_isStillActive(context)) return;
    await _performAndReport(context, action, message);
  }

  Future<void> _performAndReport(
    BuildContext context,
    ScheduledMessageAction action,
    ScheduledMessage message,
  ) async {
    try {
      final result = await _perform(context, action, message);
      if (result == null || !context.mounted) return;
      if (_resultText(L10n.of(context)!, result) case final text?) {
        TwakeSnackBar.showError(context, text);
      }
    } on ScheduledMessageException catch (error) {
      if (!context.mounted) return;
      TwakeSnackBar.showError(
        context,
        const ScheduledMessageErrorText().ofAction(L10n.of(context)!, error),
      );
    }
  }

  ScheduledMessageActionsController get _actions =>
      ref.read(scheduledMessageActionsControllerProvider(roomId).notifier);

  bool _isStillActive(BuildContext context) =>
      context.mounted && isActiveAccount();

  Future<ScheduledMessageActionResult?> _perform(
    BuildContext context,
    ScheduledMessageAction action,
    ScheduledMessage message,
  ) async {
    switch (action) {
      case ScheduledMessageAction.edit:
        await _edit(context, message);
        return null;
      case ScheduledMessageAction.changeTime:
        final sendAt = await ScheduleMessagePicker(
          clock: clock,
        ).pick(context, current: message.sendAt);
        if (sendAt == null || !_isStillActive(context)) return null;
        return _actions.reschedule(message, sendAt: sendAt);
      case ScheduledMessageAction.sendNow:
        return _actions.sendNow(message);
      case ScheduledMessageAction.cancel:
        return _actions.cancel(message);
    }
  }

  String? _resultText(L10n l10n, ScheduledMessageActionResult result) =>
      switch (result) {
        ScheduledMessageActionResult.done => null,
        ScheduledMessageActionResult.ignoredWhileBusy =>
          l10n.scheduleErrorGeneric,
      };

  Future<void> _edit(BuildContext context, ScheduledMessage message) {
    final l10n = L10n.of(context)!;
    return showDialog<void>(
      context: context,
      builder: (_) => ScheduledMessageEditDialog(
        initialText: message.text,
        onSave: (text) async {
          if (text == message.text) return null;
          if (!_isStillActive(context)) return l10n.scheduleErrorGeneric;
          try {
            final result = await _actions.reschedule(
              message,
              sendAt: message.sendAt,
              text: text,
            );
            return _resultText(l10n, result);
          } on ScheduledMessageTimeInPast {
            return l10n.scheduledAlreadyGone;
          } on ScheduledMessageException catch (error) {
            return const ScheduledMessageErrorText().ofAction(l10n, error);
          }
        },
      ),
    );
  }
}
