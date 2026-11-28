import 'dart:ui';

import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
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
            top: false,
            bottom: false,
            // The scroll view spans the whole screen height: the top/bottom
            // insets are its padding, so content scrolls to the screen edge
            // instead of being clipped at the safe area.
            child: LayoutBuilder(
              builder: (context, constraints) {
                final padding = MediaQuery.paddingOf(context);
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: EdgeInsets.only(
                    top: padding.top,
                    bottom: padding.bottom,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight - padding.vertical,
                    ),
                    child: Center(
                      child: ValueListenableBuilder(
                        valueListenable: displayEmojiPicker,
                        builder: (context, display, child) {
                          return ReactionsDialogWidget(
                            messageWidget: messageWidget,
                            reactionWidget:
                                !showReactions || !event.room.canSendReactions
                                ? const SizedBox.shrink()
                                : display
                                ? emojiPickerBuilder(
                                    emojiData: ref
                                        .read(emojiDataProvider)
                                        .requireValue,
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
                                    child: PullDownMenu(
                                      routeTheme: PullDownMenuRouteTheme(
                                        backgroundColor:
                                            LinagoraRefColors.material()
                                                .primary[100],
                                        borderRadius: .circular(20),
                                      ),
                                      items: messageContextMenu(event)
                                          .map(
                                            (item) => PullDownMenuItem(
                                              title: item.getTitle(
                                                context,
                                                event,
                                              ),
                                              itemTheme: themeContextMenu(item),
                                              icon: item.getIcon(event),
                                              onTap: () => item.onTap(context),
                                              iconWidget: iconContextMenu(
                                                event,
                                                item,
                                              ),
                                              iconColor: item.getIconColor(
                                                context,
                                                event,
                                              ),
                                            ),
                                          )
                                          .toList(),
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
