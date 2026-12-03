import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/data/poll/datasources_impl/new_poll_source.provider.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/poll/poll_failure_message.dart';
import 'package:twake_chat/pages/poll/widgets/new_poll_sheet.dart';
import 'package:twake_chat/utils/adaptive_bottom_sheet.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class NewPollFlow {
  const NewPollFlow();

  Future<void> run(
    BuildContext context,
    WidgetRef ref, {
    required String roomId,
  }) async {
    final poll = await showAdaptiveBottomSheet<NewPoll>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const NewPollSheet(),
    );
    if (poll == null || !context.mounted) return;
    try {
      await ref.read(newPollSourceProvider).startPoll(roomId, poll);
    } on PollException catch (error) {
      if (!context.mounted) return;
      TwakeSnackBar.show(
        context,
        const PollFailureMessage().of(L10n.of(context)!, error),
      );
    }
  }
}
