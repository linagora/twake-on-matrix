import 'dart:async';

import 'package:twake_chat/domain/exception/video_call/video_call_exception.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/watch_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/domain/video_call/usecases/start_video_call_usecase.provider.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_video_call_controller.dart';
import 'package:twake_chat/pages/chat/chat_video_call_state.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/notes_room_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_call_extension.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pull_down_button/pull_down_button.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ChatVideoCallButton extends ConsumerStatefulWidget {
  final ChatController controller;

  const ChatVideoCallButton(this.controller, {super.key});

  @override
  ConsumerState<ChatVideoCallButton> createState() =>
      _ChatVideoCallButtonState();
}

class _ChatVideoCallButtonState extends ConsumerState<ChatVideoCallButton> {
  Future<void> _start(String baseUrl) async {
    if (!mounted) return;
    final room = widget.controller.room;
    final userId = room?.client.userID;
    if (room == null || userId == null) return;
    final l10n = L10n.of(context)!;
    try {
      await ref
          .read(chatVideoCallControllerProvider(userId, room.id).notifier)
          .start(
            ref.read(startVideoCallUseCaseProvider(room.client)),
            baseUrl: baseUrl,
            startedTitle: l10n.videoCallStartedTitle,
          );
    } on VideoCallException {
      if (!mounted) return;
      TwakeSnackBar.showError(
        context,
        l10n.failedToStartVideoCall,
        onRetry: () => _start(baseUrl),
      );
    }
  }

  void _openCall({bool? ring}) {
    final room = widget.controller.room;
    if (room == null) return;
    unawaited(
      CallScreen.open(
        context,
        roomId: room.id,
        title: room.getLocalizedDisplayname(),
        avatarUrl: room.avatar,
        ring: ring,
      ),
    );
  }

  void _offerRingChoice() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final l10n = L10n.of(context)!;
    unawaited(
      showPullDownMenu(
        context: context,
        position: box.localToGlobal(Offset.zero) & box.size,
        items: [
          PullDownMenuItem(
            title: l10n.startCall,
            icon: Icons.ring_volume_outlined,
            onTap: () => _openCall(ring: true),
          ),
          PullDownMenuItem(
            title: l10n.startCallWithoutRinging,
            icon: Icons.volume_off_outlined,
            onTap: () => _openCall(ring: false),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.controller.room;
    final userId = room?.client.userID;
    final (:tokenServiceUrl, :meetUrl) = ref.watch(
      loginHomeserverSummaryProvider.select(
        (summary) => (
          tokenServiceUrl: summary?.callTokenServiceUrl,
          meetUrl: summary?.videoCallBaseUrl,
        ),
      ),
    );
    final isSavedMessages = ref.watch(
      savedMessagesRoomIdProvider.select(
        (id) => room?.isSavedMessagesRoom(id.value) ?? false,
      ),
    );
    if (room == null ||
        userId == null ||
        isSavedMessages ||
        !widget.controller.canStartVideoCall(tokenServiceUrl ?? meetUrl)) {
      return const SizedBox.shrink();
    }
    final l10n = L10n.of(context)!;
    if (room.canJoinInAppCall(tokenServiceUrl)) {
      return TwakeIconButton(
        icon: Icons.videocam_outlined,
        tooltip: l10n.startCall,
        onTap: _openCall,
        onLongPress: _offerRingChoice,
        tooltipTriggerMode: TooltipTriggerMode.manual,
        preferBelow: false,
      );
    }
    // D15: a member who may not write the call membership keeps the Meet link.
    if (meetUrl == null) return const SizedBox.shrink();
    if (ref.watch(chatVideoCallControllerProvider(userId, room.id))
        is ChatVideoCallStarting) {
      return const Padding(
        padding: EdgeInsets.all(8),
        child: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return TwakeIconButton(
      icon: Icons.videocam_outlined,
      tooltip: l10n.startVideoCall,
      onTap: () => unawaited(_start(meetUrl)),
      preferBelow: false,
    );
  }
}
