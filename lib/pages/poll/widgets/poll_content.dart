import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/poll/poll_failure_message.dart';
import 'package:twake_chat/pages/poll/poll_send_state.dart';
import 'package:twake_chat/pages/poll/providers/poll_controller.dart';
import 'package:twake_chat/pages/poll/widgets/poll_card.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class PollContent extends ConsumerWidget {
  const PollContent({
    super.key,
    required this.pollRef,
    required this.sendState,
    required this.textColor,
    required this.endOfBubbleWidget,
    this.removedNotice,
    this.onSelectMessage,
  });

  final PollRef pollRef;
  final PollSendState sendState;
  final Color textColor;
  final Widget endOfBubbleWidget;
  final String? removedNotice;
  final VoidCallback? onSelectMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final removed = removedNotice;
    if (removed != null) {
      return Text(removed, style: TextStyle(color: textColor));
    }
    if (sendState == PollSendState.failed) {
      return _PollSendFailed(textColor: textColor);
    }
    if (sendState == PollSendState.sending) return const _PollLoading();
    final provider = pollControllerProvider(pollRef);
    final select = onSelectMessage;
    final state = ref.watch(provider);
    final poll = state.value;
    if (poll != null) {
      return PollCard(
        poll: poll,
        textColor: textColor,
        endOfBubbleWidget: endOfBubbleWidget,
        onChoose: select == null
            ? (optionId) =>
                  _choose(context, ref.read(provider.notifier), optionId)
            : (_) => select(),
        onTapEnded:
            select ??
            () =>
                TwakeSnackBar.show(context, L10n.of(context)!.pollEndedNotice),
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

class _PollSendFailed extends StatelessWidget {
  const _PollSendFailed({required this.textColor});

  static const _iconSize = 16.0;
  static const _gap = 4.0;

  final Color textColor;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        Icons.error_outline,
        size: _iconSize,
        color: Theme.of(context).colorScheme.error,
      ),
      const SizedBox(width: _gap),
      Flexible(
        child: Text(
          L10n.of(context)!.pollStartFailed,
          style: LinagoraTextStyle.material().bodySmall.copyWith(
            color: textColor,
          ),
        ),
      ),
    ],
  );
}
