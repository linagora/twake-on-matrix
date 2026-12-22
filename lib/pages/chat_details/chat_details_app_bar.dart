import 'dart:math';

import 'package:twake_chat/pages/chat_details/chat_details_group_description_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_header_stack.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view_style.dart';
import 'package:twake_chat/pages/chat_details/room_mobile_notifications/room_mobile_notifications_switch.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/widgets/app_bars/collapsing_tabs_sliver_app_bar.dart';

class ChatDetailsAppBar extends StatefulWidget {
  const ChatDetailsAppBar({
    super.key,
    required this.room,
    required this.onToggleNotification,
    required this.muteNotifier,
    this.onSearch,
    this.onMessage,
    this.onShare,
    required this.tabList,
    required this.tabController,
    required this.innerBoxIsScrolled,
  });

  final Room room;
  final VoidCallback onToggleNotification;
  final ValueNotifier<PushRuleState> muteNotifier;

  /// `null` where there is nothing to search: a space.
  final VoidCallback? onSearch;
  final VoidCallback? onMessage;
  final VoidCallback? onShare;
  final bool innerBoxIsScrolled;
  final List<ChatDetailsPage> tabList;
  final TabController? tabController;

  @override
  State<ChatDetailsAppBar> createState() => _ChatDetailsAppBarState();
}

class _ChatDetailsAppBarState extends State<ChatDetailsAppBar>
    with SingleTickerProviderStateMixin {
  late final LinagoraSysColors sysColor;
  late final AnimationController animationController;

  static const int _animationDuration = 100;
  static const double _groupInfoHeight = 224;
  static const double _actionsHeight = 69;
  static const double _actionsExpandedBottomPadding = 16;

  double descriptionHeight = 0;

  @override
  void initState() {
    super.initState();
    sysColor = LinagoraSysColors.material();
    animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _animationDuration),
    );
  }

  @override
  void dispose() {
    animationController.dispose();
    super.dispose();
  }

  void _handleGroupInfoTap() {
    if (animationController.isCompleted) {
      animationController.reverse();
    } else {
      animationController.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final groupInfoHeight =
        _groupInfoHeight +
        ChatDetailViewStyle.textGrowth(
          context,
          ChatDetailViewStyle.groupInfoTextHeight,
        );
    return SliverOverlapAbsorber(
      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          return AnimatedBuilder(
            animation: animationController,
            builder: (context, _) {
              final screenWidth = constraints.crossAxisExtent;
              double maxGroupInfoHeight =
                  screenWidth - _actionsHeight - _actionsExpandedBottomPadding;
              maxGroupInfoHeight = max(
                groupInfoHeight,
                min(maxGroupInfoHeight, 300),
              );

              final animatedGroupInfoHeight = Tween<double>(
                begin: groupInfoHeight,
                end: maxGroupInfoHeight,
              ).transform(animationController.value);

              final animatedActionHeight = Tween<double>(
                begin: _actionsHeight,
                end: _actionsHeight + _actionsExpandedBottomPadding,
              ).transform(animationController.value);

              final headerHeight =
                  animatedGroupInfoHeight +
                  animatedActionHeight +
                  descriptionHeight;

              return CollapsingTabsSliverAppBar(
                backgroundColor: sysColor.onPrimary,
                headerHeight: headerHeight,
                tabTitles: widget.tabList
                    .map((page) => page.getTitle(context))
                    .toList(),
                tabController: widget.tabController,
                innerBoxIsScrolled: widget.innerBoxIsScrolled,
                header: ColoredBox(
                  color: sysColor.surfaceVariant,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ChatDetailsHeaderStack(
                        room: widget.room,
                        animationController: animationController,
                        groupInfoHeight: groupInfoHeight,
                        maxGroupInfoHeight: maxGroupInfoHeight,
                        onMessage: widget.onMessage,
                        onSearch: widget.onSearch,
                        onShare: widget.onShare,
                        onToggleNotification: widget.onToggleNotification,
                        muteNotifier: widget.muteNotifier,
                        onGroupInfoTap: _handleGroupInfoTap,
                      ),
                      ChatDetailsGroupDescriptionView(
                        topic: widget.room.topic,
                        above: widget.room.isSpace
                            ? null
                            : Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  16,
                                  16,
                                  0,
                                ),
                                child: Material(
                                  color: sysColor.onPrimary,
                                  borderRadius: BorderRadius.circular(8),
                                  child: RoomMobileNotificationsSwitch(
                                    roomId: widget.room.id,
                                  ),
                                ),
                              ),
                        onHeightCalculated: (height) {
                          setState(() {
                            descriptionHeight = height;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
