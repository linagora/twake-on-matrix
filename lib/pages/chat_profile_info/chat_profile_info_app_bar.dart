import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view_style.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_app_bar_view.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_style.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/presentation/extensions/contact/unified_contact_extension.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/presentation/extensions/contact/matrix_user_profile_extension.dart';

class ChatProfileInfoAppBar extends StatefulWidget {
  final ValueNotifier<Either<Failure, Success>> userInfoNotifier;
  final Room? room;
  final User? user;
  final PresentationContact? presentationContact;
  final List<ChatDetailsPage> tabList;
  final TabController? tabController;
  final bool isDraftInfo;
  final Uri? avatarUri;
  final String? displayName;
  final String? matrixId;
  final ValueNotifier<bool> isBlockedUserNotifier;
  final void Function()? onUnblockUser;
  final void Function()? onBlockUser;
  final ValueNotifier<bool?> blockUserLoadingNotifier;
  final void Function(BuildContext context, Room? room)? onLeaveChat;
  final VoidCallback? onReportChat;
  final VoidCallback? onReportUser;
  final bool innerBoxIsScrolled;
  final VoidCallback onMessage;
  final VoidCallback onSearch;

  const ChatProfileInfoAppBar({
    super.key,
    required this.userInfoNotifier,
    this.room,
    this.user,
    this.presentationContact,
    required this.isDraftInfo,
    required this.tabList,
    this.tabController,
    this.avatarUri,
    this.displayName,
    this.matrixId,
    required this.isBlockedUserNotifier,
    this.onUnblockUser,
    this.onBlockUser,
    required this.blockUserLoadingNotifier,
    this.onLeaveChat,
    this.onReportChat,
    this.onReportUser,
    required this.innerBoxIsScrolled,
    required this.onMessage,
    required this.onSearch,
  });

  @override
  State<ChatProfileInfoAppBar> createState() => _ChatProfileInfoAppBarState();
}

class _ChatProfileInfoAppBarState extends State<ChatProfileInfoAppBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController animationController;
  static const int _animationDuration = 100;

  ValueNotifier<bool> isExpandedAvatar = ValueNotifier(false);
  final ValueNotifier<Profile?> _profileNotifier = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _animationDuration),
    );
    _loadProfileIfNeeded();
  }

  @override
  void didUpdateWidget(ChatProfileInfoAppBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.presentationContact?.matrixId !=
        widget.presentationContact?.matrixId) {
      _loadProfileIfNeeded();
    }
  }

  Future<void> _loadProfileIfNeeded() async {
    if (!mounted) return;
    final matrixId = widget.presentationContact?.matrixId;
    if (matrixId != null) {
      try {
        final profile = await ProviderScope.containerOf(
          context,
          listen: false,
        ).read(matrixUserProfileProvider(matrixId).future);
        if (!mounted) return;
        _profileNotifier.value = profile.toProfile(matrixId);
      } catch (_) {
        if (!mounted) return;
        _profileNotifier.value = null;
      }
    } else {
      _profileNotifier.value = null;
    }
  }

  @override
  void dispose() {
    animationController.dispose();
    isExpandedAvatar.dispose();
    _profileNotifier.dispose();
    super.dispose();
  }

  void _handleGroupInfoTap() {
    if (!mounted) return;
    if (animationController.isCompleted) {
      animationController.reverse();
      Future.delayed(const Duration(milliseconds: _animationDuration)).then((
        _,
      ) {
        if (!mounted) return;
        isExpandedAvatar.value = false;
      });
    } else {
      isExpandedAvatar.value = true;
      Future.delayed(const Duration(milliseconds: _animationDuration)).then((
        _,
      ) {
        if (!mounted) return;
        animationController.forward();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SliverOverlapAbsorber(
      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
      sliver: ValueListenableBuilder(
        valueListenable: isExpandedAvatar,
        builder: (context, isExpanded, _) {
          return _SizedAppBar(
            userInfoNotifier: widget.userInfoNotifier,
            room: widget.room,
            user: widget.user,
            contact: widget.presentationContact,
            builder: (context, height) {
              final totalHeight = isExpanded
                  ? height
                  : height -
                        (ChatProfileInfoStyle.maxAvatarHeight -
                            ChatProfileInfoStyle.toolbarHeightSliverAppBar);
              final tabBar = _buildTabBar(context);
              return SliverAppBar(
                backgroundColor: LinagoraSysColors.material().surfaceVariant,
                toolbarHeight: 0,
                expandedHeight: totalHeight + tabBar.preferredSize.height,
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.pin,
                  background: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: totalHeight),
                      child: ValueListenableBuilder<Profile?>(
                        valueListenable: _profileNotifier,
                        builder: (context, profile, _) {
                          return AnimatedBuilder(
                            animation: animationController,
                            builder: (context, _) {
                              final contact = widget.presentationContact;
                              if (contact?.matrixId != null) {
                                return ChatProfileInfoAppBarView(
                                  groupInfoHeight: ChatProfileInfoStyle
                                      .toolbarHeightSliverAppBar,
                                  maxGroupInfoHeight:
                                      ChatProfileInfoStyle.maxAvatarHeight,
                                  avatarUri: profile?.avatarUrl,
                                  displayName:
                                      profile?.displayName ??
                                      contact!.displayName,
                                  matrixId: contact?.matrixId,
                                  userInfoNotifier: widget.userInfoNotifier,
                                  isBlockedUserNotifier:
                                      widget.isBlockedUserNotifier,
                                  onUnblockUser: widget.onUnblockUser,
                                  onBlockUser: widget.onBlockUser,
                                  blockUserLoadingNotifier:
                                      widget.blockUserLoadingNotifier,
                                  room: widget.room,
                                  onLeaveChat: () => widget.onLeaveChat?.call(
                                    context,
                                    widget.room,
                                  ),
                                  onReportChat: widget.onReportChat,
                                  onReportUser: widget.onReportUser,
                                  onChatInfoTap: _handleGroupInfoTap,
                                  animationController: animationController,
                                  onSearch: widget.onSearch,
                                  onMessage: widget.onMessage,
                                );
                              }
                              if (contact != null) {
                                return ChatProfileInfoAppBarView(
                                  groupInfoHeight: ChatProfileInfoStyle
                                      .toolbarHeightSliverAppBar,
                                  maxGroupInfoHeight:
                                      ChatProfileInfoStyle.maxAvatarHeight,
                                  displayName: contact.displayName,
                                  matrixId: contact.matrixId,
                                  userInfoNotifier: widget.userInfoNotifier,
                                  isBlockedUserNotifier:
                                      widget.isBlockedUserNotifier,
                                  onUnblockUser: widget.onUnblockUser,
                                  onBlockUser: widget.onBlockUser,
                                  blockUserLoadingNotifier:
                                      widget.blockUserLoadingNotifier,
                                  room: widget.room,
                                  onLeaveChat: () => widget.onLeaveChat?.call(
                                    context,
                                    widget.room,
                                  ),
                                  onReportChat: widget.onReportChat,
                                  onReportUser: widget.onReportUser,
                                  onChatInfoTap: _handleGroupInfoTap,
                                  animationController: animationController,
                                  avatarUri: widget.avatarUri,
                                  onSearch: widget.onSearch,
                                  onMessage: widget.onMessage,
                                );
                              }
                              return ChatProfileInfoAppBarView(
                                groupInfoHeight: ChatProfileInfoStyle
                                    .toolbarHeightSliverAppBar,
                                maxGroupInfoHeight:
                                    ChatProfileInfoStyle.maxAvatarHeight,
                                avatarUri: widget.user?.avatarUrl,
                                displayName: widget.user?.calcDisplayname(),
                                matrixId: widget.user?.id,
                                userInfoNotifier: widget.userInfoNotifier,
                                isBlockedUserNotifier:
                                    widget.isBlockedUserNotifier,
                                onUnblockUser: widget.onUnblockUser,
                                onBlockUser: widget.onBlockUser,
                                blockUserLoadingNotifier:
                                    widget.blockUserLoadingNotifier,
                                room: widget.room,
                                onLeaveChat: () => widget.onLeaveChat?.call(
                                  context,
                                  widget.room,
                                ),
                                onReportChat: widget.onReportChat,
                                onReportUser: widget.onReportUser,
                                onChatInfoTap: _handleGroupInfoTap,
                                animationController: animationController,
                                onSearch: widget.onSearch,
                                onMessage: widget.onMessage,
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
                automaticallyImplyLeading: false,
                pinned: true,
                forceElevated: widget.innerBoxIsScrolled,
                bottom: tabBar,
              );
            },
          );
        },
      ),
    );
  }

  TabBar _buildTabBar(BuildContext context) {
    return TabBar(
      physics: const NeverScrollableScrollPhysics(),
      overlayColor: WidgetStateProperty.all(Colors.transparent),
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorColor: Theme.of(context).colorScheme.primary,
      indicatorPadding: ChatProfileInfoStyle.indicatorPadding,
      indicatorWeight: ChatProfileInfoStyle.indicatorWeight,
      labelStyle: ChatProfileInfoStyle.tabBarLabelStyle(context),
      unselectedLabelStyle: ChatProfileInfoStyle.tabBarUnselectedLabelStyle(
        context,
      ),
      tabs: widget.tabList.map((page) {
        return Tab(
          child: Text(
            page.getTitle(context),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.fade,
          ),
        );
      }).toList(),
      controller: widget.tabController,
    );
  }
}

class _SizedAppBar extends StatelessWidget {
  const _SizedAppBar({
    required this.userInfoNotifier,
    required this.user,
    required this.contact,
    required this.builder,
    this.room,
  });

  final ValueNotifier<Either<Failure, Success>> userInfoNotifier;
  final User? user;
  final PresentationContact? contact;
  final Widget Function(BuildContext context, double height) builder;
  final Room? room;

  double getToolbarHeight(
    BuildContext context,
    Either<Failure, Success> userInfoNotifier,
    List<UnifiedContact> contacts,
  ) {
    final height = userInfoNotifier.fold(
      (failure) => ChatDetailViewStyle.minToolbarHeightSliverAppBar,
      (success) {
        if (success is GettingUserInfo) {
          return ChatDetailViewStyle.mediumToolbarHeightSliverAppBar;
        }
        if (success is GetUserInfoSuccess) {
          if (success.userInfo.emails != null &&
              success.userInfo.phones != null) {
            if (room != null) {
              return ChatDetailViewStyle.maxToolbarHeightSliverAppBar;
            }
            return ChatDetailViewStyle.mediumToolbarHeightSliverAppBar;
          }

          if (success.userInfo.emails != null ||
              success.userInfo.phones != null) {
            return getIt.get<ResponsiveUtils>().isMobile(context)
                ? ChatDetailViewStyle.minToolbarHeightSliverAppBar
                : ChatDetailViewStyle.mediumToolbarHeightSliverAppBar;
          }

          return ChatDetailViewStyle.minToolbarHeightSliverAppBar;
        }
        return ChatDetailViewStyle.minToolbarHeightSliverAppBar;
      },
    );

    double additionalHeight = 0;
    final matrixId = contact?.matrixId ?? user?.id;
    final canAddContact =
        matrixId != null &&
        !contacts.any(
          (contact) =>
              contact.isAddressBookContact && contact.matrixId == matrixId,
        );
    if (canAddContact) {
      additionalHeight += ChatDetailViewStyle.chatInfoAddContactHeight;
    }
    if (room?.isDirectChat == true) {
      additionalHeight += ChatDetailViewStyle.chatInfoReportRowHeight;
    }
    if (matrixId != null) {
      additionalHeight += ChatDetailViewStyle.chatInfoReportRowHeight;
    }

    return height + additionalHeight;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: userInfoNotifier,
      builder: (context, lookupContact, _) {
        return Consumer(
          builder: (context, ref, child) {
            final contacts =
                ref.watch(contactsControllerProvider).asData?.value ??
                const <UnifiedContact>[];
            return builder(
              context,
              getToolbarHeight(context, lookupContact, contacts),
            );
          },
        );
      },
    );
  }
}
