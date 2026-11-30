import 'dart:ui';

import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';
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
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
              child: Container(color: const Color(0xFF636363).withOpacity(0.2)),
            ),
          ),
          SafeArea(
            key: dialogSafeAreaKey,
            child: Center(
              child: ValueListenableBuilder(
                valueListenable: displayEmojiPicker,
                builder: (context, display, child) {
                  return ReactionsDialogWidget(
                    messageWidget: _FadingScrollPreview(child: messageWidget),
                    reactionWidget:
                        !showReactions || !event.room.canSendReactions
                        ? const SizedBox.shrink()
                        : display
                        ? emojiPickerBuilder(
                            emojiData: ref.read(emojiDataProvider).requireValue,
                            myReaction: myReaction,
                            event: event,
                            relatesTo: relatesTo,
                          )
                        : null,
                    isOwnMessage: event.isOwnMessage,
                    emojis: AppConfig.emojisDefault,
                    enableMoreEmojiWidget: true,
                    onPickEmojiReactionAction: () {
                      displayEmojiPicker.value = true;
                    },
                    myEmojiReacted: relatesTo?['key'] ?? '',
                    onClickEmojiReactionAction: (emoji) =>
                        onToggleEmojiReaction?.call(emoji, event),
                    contextMenuWidget: display
                        ? const SizedBox()
                        : Padding(
                            padding: const .only(top: 16),
                            child: _PagedContextMenu(
                              event: event,
                              actions: messageContextMenu(event),
                              themeContextMenu: themeContextMenu,
                              iconContextMenu: iconContextMenu,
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
    return PullDownMenu(
      routeTheme: PullDownMenuRouteTheme(
        backgroundColor: LinagoraRefColors.material().primary[100],
        borderRadius: .circular(20),
      ),
      items: [
        ...page.map(_buildActionItem),
        if (hasMorePage) ...[
          const PullDownMenuDivider.large(),
          _buildMoreItem(pages.last.first),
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

  PullDownMenuItem _buildMoreItem(MessageContextMenuAction themeSource) {
    return PullDownMenuItem(
      title: L10n.of(context)!.more,
      itemTheme: widget.themeContextMenu(themeSource),
      icon: Icons.more_horiz,
      tapHandler: PullDownMenuItem.noPopTapHandler,
      onTap: () => setState(() => _showsMorePage = !_showsMorePage),
    );
  }
}

class _FadingScrollPreview extends StatefulWidget {
  final Widget child;

  const _FadingScrollPreview({required this.child});

  @override
  State<_FadingScrollPreview> createState() => _FadingScrollPreviewState();
}

class _FadingScrollPreviewState extends State<_FadingScrollPreview> {
  static const double _fadeExtent = 32;

  final ValueNotifier<bool> _hasContentBelow = ValueNotifier(false);

  @override
  void dispose() {
    _hasContentBelow.dispose();
    super.dispose();
  }

  bool _onScrollMetrics(ScrollMetrics metrics, int depth) {
    if (depth == 0) {
      _hasContentBelow.value = metrics.extentAfter > 0;
    }
    return false;
  }

  Shader _fadeShader(Rect bounds, {required bool hasContentBelow}) {
    final fadeStart = hasContentBelow && bounds.height > _fadeExtent
        ? 1 - _fadeExtent / bounds.height
        : 1.0;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.white,
        Colors.white,
        hasContentBelow ? Colors.transparent : Colors.white,
      ],
      stops: [0, fadeStart, 1],
    ).createShader(bounds);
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
          valueListenable: _hasContentBelow,
          builder: (context, hasContentBelow, child) => ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) =>
                _fadeShader(bounds, hasContentBelow: hasContentBelow),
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
