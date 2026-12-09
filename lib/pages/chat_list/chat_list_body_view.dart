import 'package:animations/animations.dart';
import 'package:twake_chat/widgets/offline_banner/offline_banner.dart';
import 'package:twake_chat/pages/chat_list/chat_list.dart';
import 'package:twake_chat/pages/chat_list/chat_list_body_view_style.dart';
import 'package:twake_chat/pages/chat_list/chat_list_skeleton.dart';
import 'package:twake_chat/pages/chat_list/chat_list_view_builder.dart';
import 'package:twake_chat/pages/chat_list/notification_reminder/notification_reminder_banner.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_room_list_extension.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/stream_extension.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

class ChatListBodyView extends StatelessWidget {
  final ChatListController controller;

  /// Shown at the top of the body, collapsing with the list; null when the
  /// header is the fixed app bar of the Scaffold.
  final Widget? header;
  final double headerHeight;

  /// Room the [header] gets above [headerHeight] at the top of the list for
  /// its search field, which then scrolls away while the rest stays pinned.
  final double searchFieldExtent;

  const ChatListBodyView(
    this.controller, {
    super.key,
    this.header,
    this.headerHeight = 0,
    this.searchFieldExtent = 0,
  });

  Widget _withHeader(Widget content) => header == null
      ? content
      : Column(
          children: [
            SizedBox(height: headerHeight + searchFieldExtent, child: header),
            Expanded(child: content),
          ],
        );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: FocusManager.instance.primaryFocus?.unfocus,
      excludeFromSemantics: true,
      behavior: HitTestBehavior.translucent,
      child: PageTransitionSwitcher(
        transitionBuilder:
            (
              Widget child,
              Animation<double> primaryAnimation,
              Animation<double> secondaryAnimation,
            ) {
              return SharedAxisTransition(
                animation: primaryAnimation,
                secondaryAnimation: secondaryAnimation,
                transitionType: SharedAxisTransitionType.vertical,
                fillColor: LinagoraSysColors.material().onPrimary,
                child: child,
              );
            },
        child: SlidableAutoCloseBehavior(
          // The rooms are read from the database after the first frame: until
          // then an account that synced before is not an account without chat.
          child: FutureBuilder<void>(
            key: ValueKey(controller.activeClient.userID.toString()),
            future: controller.activeClient.roomsLoading,
            builder: (context, roomsLoading) =>
                roomsLoading.connectionState == ConnectionState.waiting &&
                    controller.activeClient.listedRooms.isEmpty
                ? _withHeader(
                    const Column(
                      children: [
                        OfflineBanner(),
                        Expanded(child: ChatListSkeleton()),
                      ],
                    ),
                  )
                : StreamBuilder(
                    key: ValueKey(controller.activeClient.userID.toString()),
                    stream: controller.activeClient.onSync.stream
                        .where((s) => s.hasRoomUpdate)
                        .rateLimit(const Duration(seconds: 1)),
                    builder: (context, _) {
                      if (controller.activeClient.prevBatch != null) {
                        final rooms = controller.activeClient.listedRooms;
                        if (rooms.isEmpty) {
                          return _withHeader(
                            Column(
                              mainAxisAlignment: MainAxisAlignment.start,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const OfflineBanner(),
                                const NotificationReminderBanner(),
                                Padding(
                                  padding: ChatListBodyViewStyle
                                      .paddingIconSkeletons,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SvgPicture.asset(
                                        Assets.images.icSkeletons.path,
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding:
                                      ChatListBodyViewStyle.paddingOwnProfile,
                                  child: FutureBuilder<Profile?>(
                                    future: controller.activeClient
                                        .fetchOwnProfile(getFromRooms: false),
                                    builder: (context, snapshotProfile) {
                                      if (snapshotProfile.connectionState !=
                                          ConnectionState.done) {
                                        return const SizedBox();
                                      }
                                      final name =
                                          snapshotProfile.data?.displayName ??
                                          '👋';
                                      return Column(
                                        children: [
                                          Text(
                                            L10n.of(
                                              context,
                                            )!.welcomeToTwake(name),
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleLarge,
                                            textAlign: TextAlign.center,
                                          ),
                                          Padding(
                                            padding: ChatListBodyViewStyle
                                                .paddingTextStartNewChatMessage,
                                            child: Text(
                                              L10n.of(
                                                context,
                                              )!.startNewChatMessage,
                                              style: Theme.of(
                                                context,
                                              ).textTheme.bodyMedium,
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        return CustomScrollView(
                          controller: controller.scrollController,
                          slivers: [
                            if (header != null)
                              ValueListenableBuilder(
                                valueListenable: controller.selectModeNotifier,
                                builder: (context, selectMode, _) => SliverAppBar(
                                  floating: searchFieldExtent == 0,
                                  snap: searchFieldExtent == 0,
                                  pinned:
                                      selectMode.isSelectMode ||
                                      searchFieldExtent > 0,
                                  primary: false,
                                  automaticallyImplyLeading: false,
                                  toolbarHeight: headerHeight,
                                  expandedHeight:
                                      headerHeight +
                                      (selectMode.isSelectMode
                                          ? 0
                                          : searchFieldExtent),
                                  titleSpacing: 0,
                                  elevation: 0,
                                  scrolledUnderElevation: 0,
                                  surfaceTintColor: Colors.transparent,
                                  backgroundColor:
                                      LinagoraSysColors.material().onPrimary,
                                  // The AppBar inside the header would otherwise take the
                                  // SliverAppBar's isScrolledUnder (overlapsContent).
                                  flexibleSpace:
                                      FlexibleSpaceBar.createSettings(
                                        currentExtent: 0,
                                        isScrolledUnder: false,
                                        child: header!,
                                      ),
                                ),
                              ),
                            const SliverToBoxAdapter(child: OfflineBanner()),
                            const SliverToBoxAdapter(
                              child: NotificationReminderBanner(),
                            ),
                            ChatListViewBuilder(
                              controller: controller,
                              rooms: rooms,
                            ),
                            // The floating bottom bar covers the end of the list.
                            SliverToBoxAdapter(
                              child: SizedBox(
                                height: MediaQuery.paddingOf(context).bottom,
                              ),
                            ),
                          ],
                        );
                      }
                      return _withHeader(
                        Column(
                          children: [
                            const OfflineBanner(),
                            Expanded(
                              child: controller.matrixState.waitForFirstSync
                                  ? const ChatListSkeleton()
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

class ExpandableTitleBuilder extends StatelessWidget {
  final String title;
  final bool isExpanded;
  final VoidCallback? onTap;

  const ExpandableTitleBuilder({
    super.key,
    required this.title,
    this.isExpanded = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: ChatListBodyViewStyle.paddingHorizontalExpandableTitleBuilder,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: LinagoraRefColors.material().neutral[40],
              ),
            ),
            Padding(
              padding: ChatListBodyViewStyle.paddingIconExpand,
              child: Icon(
                isExpanded ? Icons.expand_less : Icons.expand_more,
                size: ChatListBodyViewStyle.sizeIconExpand,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
