import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/banners/linagora_banner.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/model/chat/view_event_list_ui_state.dart';
import 'package:twake_chat/providers/connection_loss_provider.dart';

/// Hidden while offline: the offline banner already says the room will update.
class ChatRefreshFailureBanner extends ConsumerWidget {
  final ValueListenable<ViewEventListUIState> viewState;
  final VoidCallback onRetry;

  const ChatRefreshFailureBanner({
    super.key,
    required this.viewState,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loss = ref.watch(connectionLossProvider).value ?? ConnectionLoss.none;
    return ValueListenableBuilder(
      valueListenable: viewState,
      builder: (context, state, _) {
        final shows =
            loss == ConnectionLoss.none &&
            state is ViewEventListFailure &&
            state.hasCachedEvents;
        if (!shows) return const SizedBox.shrink();
        final l10n = L10n.of(context)!;
        return LinagoraBanner(
          message: l10n.chatCouldNotBeRefreshed,
          actionLabel: l10n.retry,
          onActionPressed: onRetry,
        );
      },
    );
  }
}
