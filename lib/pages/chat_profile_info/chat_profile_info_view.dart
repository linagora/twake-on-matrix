import 'package:twake_chat/widgets/app_bars/collapsing_tabs_sliver_app_bar.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view_style.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_app_bar.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/edit_contact/edit_contact_action.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

import 'package:twake_chat/pages/chat_profile_info/chat_profile_info.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_style.dart';

class ChatProfileInfoView extends StatelessWidget {
  final ChatProfileInfoController controller;

  const ChatProfileInfoView(this.controller, {super.key});

  static EditContactAction? editContactActionFor({
    String? contactMatrixId,
    String? userId,
  }) => switch (contactMatrixId ?? userId) {
    final matrixId? => EditContactAction(matrixId: matrixId),
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final user = controller.user;
    final contact = controller.presentationContact;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: TwakeAppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: L10n.of(context)!.contactInfo,
        leading: IconButton(
          tooltip: controller.widget.isInStack
              ? L10n.of(context)!.back
              : L10n.of(context)!.close,
          onPressed: controller.widget.onBack,
          icon: controller.widget.isInStack
              ? const Icon(Icons.arrow_back_ios)
              : const Icon(Icons.close),
        ),
        actions: [
          ?editContactActionFor(
            contactMatrixId: contact?.matrixId,
            userId: user?.id,
          ),
        ],
        context: context,
      ),
      body: NestedScrollView(
        physics: controller.getScrollPhysics(),
        key: controller.nestedScrollViewState,
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            ChatProfileInfoAppBar(
              userInfoNotifier: controller.userInfoNotifier,
              room: controller.room,
              user: user,
              presentationContact: contact,
              tabList: controller.tabList,
              tabController: controller.tabController,
              isDraftInfo: controller.widget.isDraftInfo,
              isBlockedUserNotifier: controller.isBlockedUser,
              onUnblockUser: controller.onUnblockUser,
              onBlockUser: controller.onBlockUser,
              blockUserLoadingNotifier: controller.blockUserLoadingNotifier,
              onLeaveChat: controller.leaveChat,
              onReportChat: controller.onReportChat,
              onReportUser: controller.onReportUser,
              innerBoxIsScrolled: innerBoxIsScrolled,
              avatarUri: user?.avatarUrl,
              displayName: user?.calcDisplayname(),
              matrixId: user?.id,
              onMessage: controller.handleOnMessage,
              onSearch: controller.handleOnSearch,
              onNewChatOpen: controller.widget.onBack,
            ),
          ];
        },
        body: ClipRRect(
          borderRadius: BorderRadius.all(
            Radius.circular(
              ChatDetailViewStyle.chatDetailsPageViewWebBorderRadius,
            ),
          ),
          child: Container(
            width: ChatDetailViewStyle.chatDetailsPageViewWebWidth,
            padding: ChatDetailViewStyle.paddingTabBarView.add(
              EdgeInsets.only(
                top: CollapsingTabsSliverAppBar.tabBarGrowth(context, [
                  for (final page in controller.tabList) page.getTitle(context),
                ]),
              ),
            ),
            decoration: ChatProfileInfoStyle.tabViewDecoration(context),
            child: TabBarView(
              physics: const NeverScrollableScrollPhysics(),
              controller: controller.tabController,
              children: controller.sharedPages().map((page) {
                return page.child;
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}
