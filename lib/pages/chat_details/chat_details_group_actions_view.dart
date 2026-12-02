import 'package:twake_chat/presentation/model/chat/chat_details/chat_details_group_action.dart';
import 'package:twake_chat/presentation/model/chat/chat_details/chat_details_message_action.dart';
import 'package:twake_chat/presentation/model/chat/chat_details/chat_details_mute_action.dart';
import 'package:twake_chat/presentation/model/chat/chat_details/chat_details_search_action.dart';
import 'package:twake_chat/presentation/model/chat/chat_details/chat_details_share_action.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:matrix/matrix.dart';

class ChatDetailsGroupActionsView extends StatelessWidget {
  const ChatDetailsGroupActionsView({
    super.key,
    this.onMessage,
    this.onSearch,
    this.onShare,
    this.onToggleNotification,
    this.muteNotifier,
    required this.animationController,
  });

  /// `null` where there is no conversation: a space.
  final VoidCallback? onMessage;
  final VoidCallback? onSearch;
  final VoidCallback? onShare;
  final VoidCallback? onToggleNotification;
  final ValueNotifier<PushRuleState>? muteNotifier;
  final AnimationController animationController;

  @override
  Widget build(BuildContext context) {
    final sysColor = LinagoraSysColors.material();
    final textTheme = Theme.of(context).textTheme;

    // When there is no mute notifier (e.g. DMs) build the action list
    // directly; otherwise listen to the notifier so the mute icon updates.
    if (muteNotifier == null) {
      return _buildActions(context, sysColor, textTheme, [
        ?_messageAction,
        ?_searchAction,
        ?_shareAction,
      ]);
    }

    return ValueListenableBuilder(
      valueListenable: muteNotifier!,
      builder: (context, value, child) {
        final actions = <ChatDetailsGroupAction>[
          ?_messageAction,
          ChatDetailsMuteAction(
            onMute: onToggleNotification ?? () {},
            isMute: value != PushRuleState.notify,
          ),
          ?_searchAction,
          ?_shareAction,
        ];

        return _buildActions(context, sysColor, textTheme, actions);
      },
    );
  }

  ChatDetailsGroupAction? get _searchAction {
    final onSearch = this.onSearch;
    return onSearch == null
        ? null
        : ChatDetailsSearchAction(onSearch: onSearch);
  }

  ChatDetailsGroupAction? get _shareAction {
    final onShare = this.onShare;
    return onShare == null ? null : ChatDetailsShareAction(onShare: onShare);
  }

  ChatDetailsGroupAction? get _messageAction {
    final onMessage = this.onMessage;
    return onMessage == null
        ? null
        : ChatDetailsMessageAction(onMessage: onMessage);
  }

  Widget _buildActions(
    BuildContext context,
    LinagoraSysColors sysColor,
    TextTheme textTheme,
    List<ChatDetailsGroupAction> actions,
  ) {
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        12,
        8,
        12,
        Tween<double>(begin: 0, end: 16).transform(animationController.value),
      ),
      child: Row(
        children: List.generate(actions.length, (index) {
          final padding = EdgeInsetsDirectional.only(
            start: index == 0 ? 0 : 12,
          );
          return Expanded(
            child: Padding(
              padding: padding,
              child: Material(
                borderRadius: BorderRadius.circular(8),
                color: sysColor.onPrimary.withValues(
                  alpha: 1 - animationController.value * 0.8,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: actions[index].onTap,
                  onTapDown: (details) =>
                      actions[index].onTapDown?.call(context, details),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsetsDirectional.fromSTEB(9, 3, 9, 6),
                    child: Column(
                      children: [
                        const SizedBox(height: 4),
                        Icon(
                          actions[index].icon,
                          size: 24,
                          color: ColorTween(
                            begin: sysColor.primary,
                            end: sysColor.onPrimary,
                          ).transform(animationController.value),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          actions[index].getTitle(context),
                          style: textTheme.labelSmall?.copyWith(
                            color: ColorTween(
                              begin: sysColor.onSurface,
                              end: sysColor.onPrimary,
                            ).transform(animationController.value),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
