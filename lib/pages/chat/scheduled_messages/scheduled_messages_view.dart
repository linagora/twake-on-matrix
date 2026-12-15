import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/room_scheduled_messages_provider.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/scheduled_message_actions_controller.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/scheduled_messages_clock_provider.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_message_action_flow.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_message_day_list.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';
import 'package:twake_chat/widgets/twake_components/twake_text_button.dart';

class ScheduledMessagesView extends ConsumerWidget {
  const ScheduledMessagesView({
    super.key,
    required this.roomId,
    required this.isEncrypted,
    required this.isActiveAccount,
  });

  final String roomId;
  final bool Function() isEncrypted;
  final bool Function() isActiveAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final messages = ref.watch(roomScheduledMessagesProvider(roomId));
    ref.watch(scheduledMessageActionsControllerProvider(roomId));
    return Scaffold(
      backgroundColor: LinagoraSysColors.material().onPrimary,
      appBar: TwakeAppBar(
        context: context,
        title: l10n.scheduledMessages,
        centerTitle: true,
        leading: TwakeIconButton(
          tooltip: l10n.back,
          icon: Icons.arrow_back_ios,
          onTap: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(child: _body(context, ref, messages)),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<ScheduledMessage>> messages,
  ) {
    if (!isActiveAccount()) return const SizedBox.shrink();
    final l10n = L10n.of(context)!;
    final list = messages.value;
    if (messages.hasError && !messages.isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.scheduledLoadFailed, textAlign: TextAlign.center),
            TwakeTextButton(
              message: l10n.retry,
              onTap: () =>
                  ref.invalidate(roomScheduledMessagesProvider(roomId)),
              borderHover: 100,
              styleMessage: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: LinagoraSysColors.material().primary,
              ),
            ),
          ],
        ),
      );
    }
    if (list == null) {
      return const CenterLoadingIndicator(
        size: TwakeProgressIndicatorSize.large,
      );
    }
    if (list.isEmpty) return Center(child: Text(l10n.scheduledEmpty));
    final clock = ref.watch(scheduledMessagesClockProvider);
    final actions = ScheduledMessageActionFlow(
      ref: ref,
      roomId: roomId,
      isEncrypted: isEncrypted,
      isActiveAccount: isActiveAccount,
      clock: clock,
    );
    return ScheduledMessageDayList(
      messages: list,
      isEncrypted: isEncrypted(),
      today: clock(),
      onLongPress: (message) => unawaited(actions.open(context, message)),
    );
  }
}
