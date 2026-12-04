import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/poll/poll_failure_message.dart';
import 'package:twake_chat/pages/poll/providers/poll_controller.dart';
import 'package:twake_chat/pages/poll/widgets/poll_card.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class PollContent extends ConsumerWidget {
  const PollContent({
    super.key,
    required this.pollRef,
    required this.isSent,
    required this.textColor,
    required this.endOfBubbleWidget,
  });

  final PollRef pollRef;
  final bool isSent;
  final Color textColor;
  final Widget endOfBubbleWidget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isSent) return const _PollLoading();
    final provider = pollControllerProvider(pollRef);
    final state = ref.watch(provider);
    final poll = state.value;
    if (poll != null) {
      return PollCard(
        poll: poll,
        textColor: textColor,
        endOfBubbleWidget: endOfBubbleWidget,
        onChoose: (optionId) =>
            _choose(context, ref.read(provider.notifier), optionId),
      );
    }
    if (state.hasError) {
      return Text(
        L10n.of(context)!.pollUnavailable,
        style: TextStyle(color: textColor),
      );
    }
    return const _PollLoading();
  }

  Future<void> _choose(
    BuildContext context,
    PollController controller,
    String optionId,
  ) async {
    try {
      await controller.choose(optionId);
    } on PollException catch (error) {
      if (!context.mounted) return;
      TwakeSnackBar.show(
        context,
        const PollFailureMessage().of(L10n.of(context)!, error),
      );
    }
  }
}

class _PollLoading extends StatelessWidget {
  const _PollLoading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(8),
    child: SizedBox.square(
      dimension: 20,
      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
    ),
  );
}
