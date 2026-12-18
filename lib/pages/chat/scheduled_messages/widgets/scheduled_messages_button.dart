import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_input_row_style.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/room_scheduled_messages_provider.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

class ScheduledMessagesButton extends ConsumerWidget {
  const ScheduledMessagesButton({
    super.key,
    required this.roomId,
    required this.inputText,
    required this.replyEvent,
    required this.onTap,
  });

  final String roomId;
  final ValueListenable<String> inputText;
  final ValueListenable<Object?> replyEvent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasMessages = ref.watch(
      roomScheduledMessagesProvider(
        roomId,
      ).select((messages) => messages.value?.isNotEmpty ?? false),
    );
    if (!hasMessages) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([inputText, replyEvent]),
      builder: (context, button) => Padding(
        padding: EdgeInsets.only(
          right: inputText.value.isEmpty && replyEvent.value == null
              ? ChatInputRowStyle.recorderWidth
              : 0,
        ),
        child: button,
      ),
      child: SizedBox(
        height: ChatInputRowStyle.chatInputRowHeight,
        child: TwakeIconButton(
          tooltip: L10n.of(context)!.scheduledMessages,
          icon: Icons.schedule_send_outlined,
          iconColor: LinagoraSysColors.material().tertiary,
          paddingAll: ChatInputRowStyle.chatInputRowPaddingBtnWeb,
          onTap: onTap,
        ),
      ),
    );
  }
}
