import 'dart:math';

import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';
import 'package:twake_chat/pages/chat/events/message/message_menu_backdrop.dart';
import 'package:twake_chat/pages/chat/events/message/message_pull_down_menu.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/providers/emoji_data_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_emoji_mart/flutter_emoji_mart.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_list_extension.dart';
import 'package:pull_down_button/pull_down_button.dart';

class MessageReactionDialog extends ConsumerWidget {
  final Event event;
  final Timeline timeline;
  final ValueNotifier<bool> displayEmojiPicker;
  final Widget messageWidget;
  final Widget Function({
    required EmojiData emojiData,
    required Event? myReaction,
    required Event event,
    required dynamic relatesTo,
  })
  emojiPickerBuilder;
  final List<MessageContextMenuAction> Function(Event) messageContextMenu;
  final PullDownMenuItemTheme Function(MessageContextMenuAction)
  themeContextMenu;
  final Widget? Function(Event, MessageContextMenuAction) iconContextMenu;
  final OnToggleEmojiReactionAction? onToggleEmojiReaction;
  final Key dialogSafeAreaKey;
  final bool showReactions;

  /// Every image of an album, when [event] leads one: the reaction marked
  /// as mine may be on any of them.
  final List<Event>? albumEvents;

  const MessageReactionDialog({
    super.key,
    required this.event,
    required this.timeline,
    required this.displayEmojiPicker,
    required this.messageWidget,
    required this.emojiPickerBuilder,
    required this.messageContextMenu,
    required this.themeContextMenu,
    required this.iconContextMenu,
    required this.dialogSafeAreaKey,
    this.onToggleEmojiReaction,
    this.albumEvents,
    this.showReactions = true,
  });

  static const double _reactionBarHeight = 56;
  static const double _reactionBarGap = 8;
  static const double _menuGap = 16;
  static const double _minPreviewHeight = 80;

  double _menuMaxHeight(double safeHeight, {required bool reactionsShown}) {
    final reactionBar = reactionsShown ? _reactionBarHeight : 0;
    return max(
      0,
      safeHeight - reactionBar - _reactionBarGap - _menuGap - _minPreviewHeight,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myReaction = (albumEvents ?? [event])
        .myReactionsIn(timeline)
        .firstOrNull;
    final relatesTo =
        (myReaction?.content as Map<String, dynamic>?)?['m.relates_to'];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).pop(),
      child: Stack(
        children: [
          const MessageMenuBackdrop(),
          SafeArea(
            key: dialogSafeAreaKey,
            child: LayoutBuilder(
              builder: (context, safeArea) => Center(
                child: ValueListenableBuilder(
                  valueListenable: displayEmojiPicker,
                  builder: (context, display, child) {
                    final reactionsShown =
                        showReactions && event.room.canSendReactions;
                    return ReactionsDialogWidget(
                      height: _reactionBarHeight,
                      paddingReactionWidget: const .only(
                        bottom: _reactionBarGap,
                      ),
                      messageWidget: _ScrollablePreview(child: messageWidget),
                      reactionWidget: !reactionsShown
                          ? const SizedBox.shrink()
                          : display
                          ? ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: max(
                                  0,
                                  safeArea.maxHeight - _reactionBarGap,
                                ),
                              ),
                              child: emojiPickerBuilder(
                                emojiData: ref
                                    .read(emojiDataProvider)
                                    .requireValue,
                                myReaction: myReaction,
                                event: event,
                                relatesTo: relatesTo,
                              ),
                            )
                          : null,
                      isOwnMessage: event.isOwnMessage,
                      emojis: AppConfig.emojisDefault,
                      enableMoreEmojiWidget: true,
                      moreEmojiWidget: Semantics(
                        button: true,
                        label: L10n.of(context)!.moreReactions,
                        excludeSemantics: true,
                        child: SizedBox.square(
                          dimension: 48,
                          child: Icon(
                            Icons.expand_circle_down,
                            size: 32,
                            color: LinagoraRefColors.material().neutral[80],
                          ),
                        ),
                      ),
                      onPickEmojiReactionAction: () {
                        displayEmojiPicker.value = true;
                      },
                      myEmojiReacted: relatesTo?['key'] ?? '',
                      onClickEmojiReactionAction: (emoji) =>
                          onToggleEmojiReaction?.call(emoji, event),
                      contextMenuWidget: display
                          ? const SizedBox()
                          : Padding(
                              padding: const .only(top: _menuGap),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: _menuMaxHeight(
                                    safeArea.maxHeight,
                                    reactionsShown: reactionsShown,
                                  ),
                                ),
                                child: _PagedContextMenu(
                                  event: event,
                                  actions: messageContextMenu(event),
                                  themeContextMenu: themeContextMenu,
                                  iconContextMenu: iconContextMenu,
                                ),
                              ),
                            ),
                      widgetAlignment: event.isOwnMessage
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PagedContextMenu extends StatefulWidget {
  final Event event;
  final List<MessageContextMenuAction> actions;
  final PullDownMenuItemTheme Function(MessageContextMenuAction)
  themeContextMenu;
  final Widget? Function(Event, MessageContextMenuAction) iconContextMenu;

  const _PagedContextMenu({
    required this.event,
    required this.actions,
    required this.themeContextMenu,
    required this.iconContextMenu,
  });

  @override
  State<_PagedContextMenu> createState() => _PagedContextMenuState();
}

class _PagedContextMenuState extends State<_PagedContextMenu> {
  bool _showsMorePage = false;

  @override
  Widget build(BuildContext context) {
    final pages = MessageContextMenuAction.pagesOf(widget.actions);
    final hasMorePage = pages.length > 1;
    final page = _showsMorePage && hasMorePage ? pages.last : pages.first;
    return MessagePullDownMenu(
      items: [
        ...page.map(_buildActionItem),
        if (hasMorePage) ...[
          const PullDownMenuDivider.large(),
          _buildMoreItem(),
        ],
      ],
    );
  }

  PullDownMenuItem _buildActionItem(MessageContextMenuAction item) {
    return PullDownMenuItem(
      title: item.getTitle(context, widget.event),
      itemTheme: widget.themeContextMenu(item),
      icon: item.getIcon(widget.event),
      onTap: () => item.onTap(context),
      iconWidget: widget.iconContextMenu(widget.event, item),
      iconColor: item.getIconColor(context, widget.event),
    );
  }

  PullDownMenuItem _buildMoreItem() {
    return PullDownMenuItem(
      title: L10n.of(context)!.more,
      itemTheme: widget.themeContextMenu(MessageContextMenuAction.copyLink),
      icon: Icons.more_horiz,
      tapHandler: PullDownMenuItem.noPopTapHandler,
      onTap: () => setState(() => _showsMorePage = !_showsMorePage),
    );
  }
}

class _ScrollablePreview extends StatefulWidget {
  final Widget child;

  const _ScrollablePreview({required this.child});

  @override
  State<_ScrollablePreview> createState() => _ScrollablePreviewState();
}

class _ScrollablePreviewState extends State<_ScrollablePreview> {
  final ValueNotifier<bool> _overflows = ValueNotifier(false);

  @override
  void dispose() {
    _overflows.dispose();
    super.dispose();
  }

  bool _onScrollMetrics(ScrollMetrics metrics, int depth) {
    if (depth == 0) {
      _overflows.value = metrics.maxScrollExtent > 0;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) =>
          _onScrollMetrics(notification.metrics, notification.depth),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) =>
            _onScrollMetrics(notification.metrics, notification.depth),
        child: ValueListenableBuilder<bool>(
          valueListenable: _overflows,
          builder: (context, overflows, child) => ClipRRect(
            key: const ValueKey('MessagePreviewBubbleClip'),
            borderRadius: overflows ? BubbleRadius.all : BorderRadius.zero,
            clipBehavior: overflows ? Clip.antiAlias : Clip.none,
            child: child,
          ),
          child: SingleChildScrollView(
            primary: false,
            physics: const ClampingScrollPhysics(),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
