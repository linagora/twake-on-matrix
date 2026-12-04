import 'package:twake_chat/pages/contacts_tab/widgets/add_contact/add_contact_dialog.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat_style.dart';
import 'package:twake_chat/pages/new_private_chat/widget/expansion_list.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/app_bars/searchable_app_bar.dart';
import 'package:twake_chat/widgets/app_bars/searchable_app_bar_style.dart';
import 'package:twake_chat/widgets/contacts_warning_banner/contacts_warning_banner_view.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';

class NewPrivateChatView extends StatelessWidget {
  final NewPrivateChatScreenState controller;

  const NewPrivateChatView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LinagoraSysColors.material().onPrimary,
      appBar: PreferredSize(
        preferredSize: SearchableAppBarStyle.preferredSize(context),
        child: SearchableAppBar(
          title: L10n.of(context)!.newChat,
          searchModeNotifier: controller.isSearchModeNotifier,
          textEditingController: controller.textEditingController,
          openSearchBar: controller.openSearchBar,
          closeSearchBar: controller.closeSearchBar,
          focusNode: controller.searchFocusNode,
        ),
      ),
      body: CustomScrollView(
        keyboardDismissBehavior: PlatformInfos.isMobile
            ? ScrollViewKeyboardDismissBehavior.manual
            : ScrollViewKeyboardDismissBehavior.onDrag,
        controller: controller.scrollController,
        slivers: [
          SliverPadding(
            padding: NewPrivateChatStyle.paddingBody,
            sliver: SliverMainAxisGroup(
              slivers: [
                SliverPadding(
                  padding: NewPrivateChatStyle.paddingWarningBanner,
                  sliver: SliverToBoxAdapter(
                    child: ContactsWarningBannerView(
                      warningBannerNotifier: controller.warningBannerNotifier,
                      closeContactsWarningBanner:
                          controller.closeContactsWarningBanner,
                      goToSettingsForPermissionActions: () =>
                          controller.displayContactPermissionDialog(context),
                      isShowMargin: false,
                    ),
                  ),
                ),
                ExpansionList(
                  presentationContactsNotifier:
                      controller.presentationContactNotifier,
                  presentationPhonebookContactNotifier:
                      controller.presentationPhonebookContactNotifier,
                  goToNewGroupChat: () => controller.goToNewGroupChat(context),
                  goToNewFeed: () => controller.goToNewFeed(context),
                  goToNewSpace: () => controller.goToNewSpace(context),
                  openSavedMessages: controller.openSavedMessages,
                  onContactTap: controller.onContactAction,
                  onExternalContactTap: controller.onExternalContactAction,
                  textEditingController: controller.textEditingController,
                  warningBannerNotifier: controller.warningBannerNotifier,
                  closeContactsWarningBanner:
                      controller.closeContactsWarningBanner,
                  goToSettingsForPermissionActions: () =>
                      controller.displayContactPermissionDialog(context),
                  goToCreateContact: () => showAddContactDialog(context),
                  phoneBookFilterSuccess: controller.phoneBookFilterSuccess,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
