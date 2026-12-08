import 'package:twake_chat/widgets/offline_banner/offline_banner.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';
import 'package:twake_chat/pages/chat/thread/unread_thread_banner.dart';
import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/pages/chat/add_contact_banner.dart';
import 'package:twake_chat/pages/chat/blocked_message_view.dart';
import 'package:twake_chat/pages/chat/blocked_user_banner.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_audio_player_widget.dart';
import 'package:twake_chat/pages/chat/chat_background.dart';
import 'package:twake_chat/pages/chat/chat_device_verifycation_banner/chat_device_verification_banner.dart';
import 'package:twake_chat/pages/chat/chat_event_list.dart';
import 'package:twake_chat/pages/chat/chat_load_failure_view.dart';
import 'package:twake_chat/pages/chat/chat_loading_view.dart';
import 'package:twake_chat/pages/chat/chat_view_body_style.dart';
import 'package:twake_chat/pages/chat/chat_view_style.dart';
import 'package:twake_chat/pages/chat/disabled_chat_input_row.dart';
import 'package:twake_chat/pages/chat/events/edit_display.dart';
import 'package:twake_chat/pages/chat/events/message_content_mixin.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_view.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/while_pinned_bar_shows.dart';
import 'package:twake_chat/pages/chat/sticky_timestamp_widget.dart';
import 'package:twake_chat/pages/chat/room_update_builder.dart';
import 'package:twake_chat/pages/chat/tombstone_display.dart';
import 'package:twake_chat/utils/room_status_extension.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/add_contact/add_contact_dialog.dart';
import 'package:twake_chat/presentation/model/chat/view_event_list_ui_state.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/date_time_extension.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:flutter/material.dart';
import 'package:flutter_emoji_mart/flutter_emoji_mart.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:go_router/go_router.dart';
import 'chat_input_row.dart';

class ChatViewBody extends StatelessWidget with MessageContentMixin {
  final ChatController controller;

  const ChatViewBody(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    // desktop_drop keeps listening even when this chat is covered/replaced
    // (e.g. user opened draftChat). Only accept drops on the active room.
    final roomId = controller.room?.id;
    final routeSegments = GoRouterState.of(context).uri.pathSegments;
    // A thread screen covers its room, which stays mounted: only the screen
    // on top takes the drop.
    final isOnTop = ModalRoute.of(context)?.isCurrent != false;
    final isRoomRoute = roomId != null && routeSegments.contains(roomId);
    final acceptDrops = isRoomRoute && isOnTop;

    return DropTarget(
      enable: acceptDrops,
      onDragDone: (details) => controller.handleDragDone(details),
      onDragEntered: controller.onDragEntered,
      onDragUpdated: controller.onDragUpdated,
      onDragExited: controller.onDragExited,
      child: Container(
        color: controller.responsive.isMobile(context)
            ? LinagoraSysColors.material().surface
            : null,
        child: Stack(
          children: <Widget>[
            const ChatBackground(),
            if (Matrix.of(context).wallpaper != null)
              Image.file(
                Matrix.of(context).wallpaper!,
                width: double.infinity,
                height: double.infinity,
                cacheWidth:
                    (MediaQuery.sizeOf(context).width *
                            MediaQuery.devicePixelRatioOf(context))
                        .round(),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
              ),
            Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Room for the banner drawn over the timeline below.
                    const ExcludeSemantics(
                      child: Visibility.maintain(
                        visible: false,
                        child: OfflineBanner(),
                      ),
                    ),
                    WhilePinnedBarShows(
                      controller: controller,
                      child: const SizedBox(
                        height: ChatViewStyle.pinnedMessageHintHeight,
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: controller.clearSingleSelectedEvent,
                        child: ValueListenableBuilder(
                          valueListenable:
                              controller.openingChatViewStateNotifier,
                          builder: (context, viewState, __) {
                            if (viewState is ViewEventListFailure &&
                                !viewState.hasCachedEvents) {
                              return ChatLoadFailureView(
                                onRetry: controller.retryLoadTimeline,
                              );
                            }
                            final isLoading =
                                viewState is ViewEventListLoading ||
                                controller.timeline == null;
                            final showsList =
                                !isLoading &&
                                (viewState is ViewEventListSuccess ||
                                    viewState is ViewEventListFailure);
                            // Keeps the same skeleton up while the list lays out hidden.
                            final content = Stack(
                              children: [
                                if (showsList)
                                  Opacity(
                                    opacity: controller.isOpeningOnUnread
                                        ? 0
                                        : 1,
                                    child: RoomUpdateBuilder(
                                      roomUpdates:
                                          controller.room!.onUpdate.stream,
                                      select: () => (
                                        controller.room!.othersReceiptsKey,
                                        controller.room!.memberStateCount,
                                      ),
                                      builder: (_) =>
                                          ChatEventList(controller: controller),
                                    ),
                                  ),
                                if (isLoading ||
                                    (showsList && controller.isOpeningOnUnread))
                                  ChatLoadingView(
                                    key: const ValueKey('chat_loading_view'),
                                    isDirectChat:
                                        controller.room?.isDirectChat == true,
                                  ),
                              ],
                            );
                            if (viewState is! ViewEventListFailure) {
                              return content;
                            }
                            final l10n = L10n.of(context)!;
                            return Column(
                              children: [
                                LinagoraBanner(
                                  message: l10n.chatCouldNotBeRefreshed,
                                  actionLabel: l10n.retry,
                                  onActionPressed: controller.retryLoadTimeline,
                                ),
                                Expanded(child: content),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(
                      height: ChatViewBodyStyle.eventListBottomSpacing,
                    ),
                    if (controller.canSendMessages) ...[
                      Center(
                        child: Container(
                          alignment: Alignment.center,
                          child: controller.room?.isAbandonedDMRoom == true
                              ? Padding(
                                  padding: EdgeInsets.only(
                                    bottom:
                                        ChatViewBodyStyle.bottomSheetPadding(
                                          context,
                                        ),
                                    left: ChatViewBodyStyle.bottomSheetPadding(
                                      context,
                                    ),
                                    right: ChatViewBodyStyle.bottomSheetPadding(
                                      context,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      if (!controller.isSupportChat)
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.all(16),
                                            foregroundColor: Theme.of(
                                              context,
                                            ).colorScheme.error,
                                          ),
                                          icon: const Icon(
                                            Icons.archive_outlined,
                                          ),
                                          onPressed: () => controller.leaveChat(
                                            context,
                                            controller.room,
                                          ),
                                          label: Text(L10n.of(context)!.leave),
                                        ),
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.all(16),
                                        ),
                                        icon: const Icon(Icons.chat_outlined),
                                        onPressed: controller.recreateChat,
                                        label: Text(
                                          L10n.of(context)!.reopenChat,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : _inputMessageWidget(context),
                        ),
                      ),
                    ] else ...[
                      const DisabledChatInputRow(),
                    ],
                  ],
                ),
                TombstoneDisplay(controller),
                Column(
                  children: [
                    const OfflineBanner(),
                    ValueListenableBuilder(
                      valueListenable: controller.isBlockedUserNotifier,
                      builder: (context, isBlockedUser, _) {
                        if (!isBlockedUser) return const SizedBox.shrink();
                        return Column(
                          children: [
                            TwakeInkWell(
                              onTap: () async => controller.onTapUnblockUser(
                                context: context,
                                client: controller.client,
                                userID: controller.user?.id ?? '',
                                displayName: controller.user?.displayName ?? '',
                              ),
                              child: const BlockedUserBanner(),
                            ),
                            Divider(
                              height: ChatViewBodyStyle.dividerSize,
                              thickness: ChatViewBodyStyle.dividerSize,
                              color: Theme.of(context).dividerColor,
                            ),
                          ],
                        );
                      },
                    ),
                    Consumer(
                      builder: (context, ref, child) {
                        final contacts =
                            ref
                                .watch(contactsControllerProvider)
                                .asData
                                ?.value ??
                            const <UnifiedContact>[];
                        final contactToAdd = controller.contactToAdd(contacts);
                        if (contactToAdd == null) {
                          return const SizedBox();
                        }

                        return AddContactBanner(
                          onTap: () => showAddContactDialog(
                            context,
                            displayName: contactToAdd.displayName,
                            matrixId: contactToAdd.id,
                          ),
                          show: controller.showAddContactBanner,
                        );
                      },
                    ),
                    if (!controller.isThread) _unreadThreadBanner(context),
                    if (controller.room != null &&
                        controller.room?.encrypted == true)
                      ChatDeviceVerificationBanner(
                        client: controller.client,
                        onRequestUndecryptedMessagesRetry: () => controller
                            .timeline
                            ?.requestKeys(onlineKeyBackupOnly: false),
                      ),
                    PinnedEventsView(controller),
                    WhilePinnedBarShows(
                      controller: controller,
                      child: Divider(
                        height: ChatViewBodyStyle.dividerSize,
                        thickness: ChatViewBodyStyle.dividerSize,
                        color: Theme.of(context).dividerColor,
                      ),
                    ),
                    ChatAudioPlayerWidget(matrix: controller.matrix),
                    SizedBox(
                      key: controller.stickyTimestampKey,
                      child: ValueListenableBuilder(
                        valueListenable: controller.stickyTimestampNotifier,
                        builder: (context, stickyTimestamp, child) {
                          return StickyTimestampWidget(
                            isStickyHeader: stickyTimestamp != null,
                            content: stickyTimestamp != null
                                ? stickyTimestamp.relativeTime(context)
                                : '',
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
            ValueListenableBuilder(
              valueListenable: controller.draggingNotifier,
              builder: (context, dragging, _) {
                if (!dragging) return const SizedBox.shrink();
                return Container(
                  color: Theme.of(context).scaffoldBackgroundColor.withOpacity(
                    ChatViewBodyStyle.dragOverlayOpacity,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.upload_outlined, size: 100),
                );
              },
            ),
            ValueListenableBuilder(
              valueListenable: controller.showEmojiPickerComposerNotifier,
              builder: (context, display, _) {
                if (!display) return const SizedBox.shrink();
                return Positioned(
                  bottom: 72,
                  right: 64,
                  child: MouseRegion(
                    onHover: (_) {
                      controller.showEmojiPickerComposerNotifier.value = true;
                    },
                    onExit: (_) async {
                      await Future.delayed(const Duration(seconds: 1));
                      controller.showEmojiPickerComposerNotifier.value = false;
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      width: ChatController.defaultMaxWidthReactionPicker,
                      height: ChatController.defaultMaxHeightReactionPicker,
                      decoration: BoxDecoration(
                        color: LinagoraRefColors.material().primary[100],
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0x0000004D).withOpacity(0.15),
                            offset: const Offset(0, 4),
                            blurRadius: 8,
                            spreadRadius: 3,
                          ),
                          BoxShadow(
                            color: const Color(0x00000026).withOpacity(0.3),
                            offset: const Offset(0, 1),
                            blurRadius: 3,
                            spreadRadius: 0,
                          ),
                        ],
                      ),
                      child: EmojiPicker(
                        emojiData: controller.emojiData,
                        recentEmoji: controller.getRecentEmoji(),
                        configuration: EmojiPickerConfiguration(
                          showRecentTab: true,
                          emojiStyle: Theme.of(
                            context,
                          ).textTheme.headlineLarge!,
                          searchEmptyTextStyle: Theme.of(context)
                              .textTheme
                              .labelMedium!
                              .copyWith(
                                color:
                                    LinagoraRefColors.material().tertiary[30],
                              ),
                          searchEmptyWidget: SvgPicture.asset(
                            Assets.images.searchEmojiEmpty.path,
                          ),
                          searchFocusNode: controller.searchEmojiFocusNode,
                        ),
                        itemBuilder: (context, emojiId, emoji, callback) {
                          return MouseRegion(
                            child: EmojiItem(
                              textStyle: Theme.of(
                                context,
                              ).textTheme.headlineLarge!,
                              onTap: () {
                                callback(emojiId, emoji);
                              },
                              emoji: emoji,
                            ),
                          );
                        },
                        onEmojiSelected: (emojiId, emoji) {
                          controller.typeEmoji(emoji);
                          unawaited(
                            controller.handleStoreRecentReactions(
                              emoji,
                              emojiId: emojiId,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _unreadThreadBanner(BuildContext context) {
    final store = controller.threadUnreadStore;
    if (store == null) return const SizedBox.shrink();
    final room = controller.room!;
    return RoomUpdateBuilder(
      roomUpdates: room.onUpdate.stream,
      select: () => room.notificationCount,
      builder: (context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final rootId = unreadThreadBannerTarget(
            mainNotificationCount: room.notificationCount,
            threads: store.threadsOf(room),
          );
          if (rootId == null) return const SizedBox.shrink();
          return UnreadThreadBanner(
            onOpen: () => ThreadRoute(
              roomid: room.id,
              rootid: rootId,
            ).push<void>(context),
          );
        },
      ),
    );
  }

  Widget _inputMessageWidget(BuildContext context) {
    return Container(
      decoration: controller.responsive.isMobile(context)
          ? BoxDecoration(
              color: LinagoraSysColors.material().surface,
              border: Border(
                top: BorderSide(
                  color: LinagoraStateLayer(
                    LinagoraSysColors.material().surfaceTint,
                  ).opacityLayer3,
                ),
              ),
            )
          : const BoxDecoration(color: Colors.transparent),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder(
            valueListenable: controller.editEventNotifier,
            builder: (context, editEvent, _) {
              if (!controller.responsive.isMobile(context)) {
                return const SizedBox.shrink();
              }

              if (editEvent == null) return const SizedBox.shrink();
              return Padding(
                padding: ChatViewBodyStyle.inputBarPadding(context),
                child: EditDisplay(
                  editEventNotifier: controller.editEventNotifier,
                  onCloseEditAction: controller.cancelEditEventAction,
                  timeline: controller.timeline,
                ),
              );
            },
          ),
          ValueListenableBuilder(
            valueListenable: controller.isBlockedUserNotifier,
            builder: (context, isBlocked, child) {
              if (!isBlocked) {
                return child ?? const SizedBox();
              }

              return const BlockedMessageView();
            },
            child: Padding(
              padding: ChatViewBodyStyle.inputBarPadding(
                context,
              ).add(const EdgeInsetsGeometry.symmetric(vertical: 8)),
              child: ChatInputRow(controller),
            ),
          ),
        ],
      ),
    );
  }
}
