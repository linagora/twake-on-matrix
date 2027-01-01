import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/poll/poll_failure_message.dart';
import 'package:twake_chat/pages/poll/providers/poll_controller.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class EndPollFlow {
  const EndPollFlow();

  bool canEnd(WidgetRef ref, PollRef poll) =>
      ref.read(pollControllerProvider(poll)).value?.canEnd ?? false;

  Future<void> run(
    BuildContext context,
    ProviderContainer container,
    PollRef poll,
  ) async {
    final l10n = L10n.of(context)!;
    final answer = await showConfirmAlertDialog(
      context: context,
      title: l10n.endPollConfirmTitle,
      message: l10n.endPollConfirmMessage,
      okLabel: l10n.endPoll,
      cancelLabel: l10n.cancel,
    );
    if (answer != ConfirmResult.ok || !context.mounted) return;
    try {
      await container.read(pollControllerProvider(poll).notifier).end();
    } on PollException catch (error) {
      if (!context.mounted) return;
      TwakeSnackBar.show(context, const PollFailureMessage().of(l10n, error));
    }
  }
}
