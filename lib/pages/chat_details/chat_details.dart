import 'package:twake_chat/domain/room_notifications/usecases/clear_mute_end_usecase.provider.dart';
import 'package:twake_chat/pages/report/report_room_mixin.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view_style.dart';
import 'package:twake_chat/pages/chat_details/providers/room_link_provider.dart';
import 'package:twake_chat/presentation/extensions/chat/copy_message_link_extension.dart';
import 'package:twake_chat/presentation/enum/chat/chat_details_screen_enum.dart';
import 'package:twake_chat/presentation/mixins/chat_details_tab_mixin.dart';
import 'package:twake_chat/presentation/mixins/handle_video_download_mixin.dart';
import 'package:twake_chat/presentation/mixins/leave_chat_mixin.dart';
import 'package:twake_chat/presentation/mixins/play_video_action_mixin.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';
import 'package:twake_chat/utils/extension/share_position_origin_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action.dart';
import 'package:twake_chat/widgets/mixins/twake_context_menu_mixin.dart';
import 'package:twake_chat/widgets/twake_cupertino_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:matrix/matrix.dart';
import 'package:share_plus/share_plus.dart';

enum AliasActions { copy, delete, setCanonical }

class ChatDetails extends ConsumerStatefulWidget {
  final String roomId;
  final bool isInStack;
  final VoidCallback? closeRightColumn;
  final VoidCallback? onTapSearch;

  const ChatDetails({
    super.key,
    required this.roomId,
    required this.isInStack,
    this.closeRightColumn,
    this.onTapSearch,
  });

  @override
  ChatDetailsController createState() => ChatDetailsController();
}

class ChatDetailsController extends ConsumerState<ChatDetails>
    with
        HandleVideoDownloadMixin,
        PlayVideoActionMixin,
        TickerProviderStateMixin,
        ChatDetailsTabMixin<ChatDetails>,
        TwakeContextMenuMixin,
        LeaveChatMixin,
        ReportRoomMixin<ChatDetails> {
  final actionsMobileAndTabletKey = ChatKeys.actionsMobileAndTablet.key;

  final actionsWebAndDesktopKey = ChatKeys.actionsWebAndDesktop.key;

  final muteNotifier = ValueNotifier<PushRuleState>(PushRuleState.notify);

  @override
  Room? get room => ref.read(matrixClientProvider).getRoomById(widget.roomId);

  @override
  ChatDetailsScreenEnum get chatType => ChatDetailsScreenEnum.group;

  String get roomId => widget.roomId;

  @override
  void initState() {
    super.initState();
    initValueNotifiers();
  }

  void initValueNotifiers() {
    muteNotifier.value = room?.pushRuleState ?? PushRuleState.notify;
  }

  @override
  void dispose() {
    super.dispose();
    muteNotifier.dispose();
  }

  void onToggleNotification() async {
    final room = this.room;
    if (room == null) return;
    final clearMuteEnd = ref.read(clearMuteEndUseCaseProvider(room.client));
    try {
      final result = await TwakeDialog.showFutureLoadingDialogFullScreen(
        future: () async {
          if (muteNotifier.value == PushRuleState.notify) {
            await room.changePushRuleState(PushRuleState.mentionsOnly);
            muteNotifier.value = PushRuleState.mentionsOnly;
          } else {
            await room.changePushRuleState(PushRuleState.notify);
            muteNotifier.value = PushRuleState.notify;
          }
          try {
            await clearMuteEnd.execute(room.id);
          } catch (e, s) {
            // The level is saved: a stale end must not report it failed.
            Logs().e('ChatDetailsController::onToggleNotification', e, s);
          }
        },
      );
      if (result.error != null) throw result.error;
    } catch (e) {
      Logs().e('ChatDetailsController.onToggleNotification', e);
      TwakeSnackBar.show(context, L10n.of(context)!.oopsSomethingWentWrong);
    }
  }

  void onTapSearch() => widget.onTapSearch?.call();

  void onTapMessage() => widget.closeRightColumn?.call();

  Future<void> onTapMoreButton(
    BuildContext context,
    TapDownDetails details,
  ) async {
    final l10n = L10n.of(context)!;
    final textStyle = Theme.of(context).textTheme.bodyMedium;
    final sysColors = LinagoraSysColors.material();
    final result = await showTwakeContextMenu(
      context: context,
      listActions: [
        ContextMenuAction(
          name: l10n.report,
          icon: Icons.flag_outlined,
          styleName: textStyle,
        ),
        ContextMenuAction(
          name: l10n.commandHint_leave,
          icon: Icons.logout,
          colorIcon: sysColors.error,
          styleName: textStyle?.copyWith(color: sysColors.error),
        ),
      ],
      offset: details.globalPosition,
    );
    switch (result) {
      case 0:
        await reportRoom(context, roomId);
        break;
      case 1:
        await leaveChat(context, room);
        break;
      default:
        break;
    }
  }

  void onTapEditButton() {
    Navigator.of(context).push(
      TwakeCupertinoPageRoute(
        builder: (context) {
          return ChatDetailsEdit(roomId: roomId);
        },
      ),
    );
  }

  Future<void> onTapShareLink() async {
    final link = ref.read(
      roomLinkProvider(roomId: roomId, alias: room?.canonicalAlias),
    );
    if (!PlatformInfos.isMobile) {
      await context.copyMessageLink(link);
      return;
    }
    final origin = context.sharePositionOrigin;
    try {
      await Share.share(link, sharePositionOrigin: origin);
    } on Exception catch (e) {
      Logs().w('ChatDetailsController.onTapShareLink', e);
      if (!mounted) return;
      await context.copyMessageLink(link);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ChatDetailViewStyle.fixedWidth,
      child: ChatDetailsView(this),
    );
  }
}
