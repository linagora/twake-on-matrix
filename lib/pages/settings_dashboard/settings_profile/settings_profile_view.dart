import 'dart:async';

import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/domain/capabilities/models/profile_edit_capabilities.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_controller.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_item.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_redirection_edit_button.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_view_mobile.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_view_style.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_view_web.dart';
import 'package:twake_chat/presentation/model/settings/settings_profile_presentation.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_adaptive_scaffold/flutter_adaptive_scaffold.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';

class SettingsProfileView extends ConsumerWidget {
  final SettingsProfileScreenState controller;
  final ProfileEditCapabilities? capabilities;
  final UserInfo? userInfo;

  const SettingsProfileView({
    super.key,
    required this.controller,
    required this.capabilities,
    required this.userInfo,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(matrixClientProvider);
    final responsive = ResponsiveUtils();
    final profileState = ref.watch(settingsProfileControllerProvider);
    final profile = profileState.value?.profile;
    final accounts = ref.watch(settingsProfileAccountsProvider);
    final hasAvatar = profile?.avatarUrl?.toString().isNotEmpty ?? false;
    return Scaffold(
      appBar: TwakeAppBar(
        title: L10n.of(context)!.profile,
        leading: responsive.isMobile(context)
            ? IconButton(
                tooltip: L10n.of(context)!.back,
                icon: const Icon(
                  Icons.arrow_back_ios,
                  size: SettingsProfileViewStyle.sizeIcon,
                ),
                onPressed: () => context.pop(),
              )
            : const SizedBox.shrink(),
        actions: [
          if (PlatformInfos.isMobile)
            TwakeIconButton(
              icon: Icons.qr_code,
              tooltip: L10n.of(context)!.showProfileQrCode,
              iconColor: LinagoraSysColors.material().primary,
              onTap: () => const ProfileQrRoute().go(context),
            ),
          ValueListenableBuilder(
            valueListenable: controller.isEditedProfileNotifier,
            builder: (context, edited, _) {
              if (!edited) {
                return SettingsProfileRedirectionEditButton(
                  capabilities: capabilities,
                  userInfo: userInfo,
                );
              }
              return Padding(
                padding: SettingsProfileViewStyle.actionButtonPadding,
                child: InkWell(
                  borderRadius: BorderRadius.circular(
                    SettingsProfileViewStyle.borderRadius,
                  ),
                  onTap: () => unawaited(controller.onUploadProfileAction()),
                  child: Padding(
                    padding: SettingsProfileViewStyle.paddingTextButton,
                    child: Text(
                      L10n.of(context)!.done,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
        centerTitle: true,
        context: context,
        withDivider: true,
      ),
      backgroundColor: backgroundColor(responsive, context),
      body: SlotLayout(
        config: <Breakpoint, SlotLayoutConfig>{
          const WidthPlatformBreakpoint(
            end: ResponsiveUtils.minDesktopWidth,
          ): SlotLayout.from(
            key: SettingsKeys.profileViewMobile.valueKey,
            builder: (_) {
              return SettingsProfileViewMobile(
                client: client,
                responsive: responsive,
                settingsProfileUIState: controller.pickAvatarUIState,
                onTapAvatar: controller.onTapAvatarInMobile,
                onTapMultipleAccountsButton: controller.onBottomButtonTap,
                isLoadingAccounts: accounts.isLoading,
                accounts: accounts.value,
                menuChildren: controller.listContextMenuBuilder(
                  context,
                  hasAvatar: hasAvatar,
                ),
                menuController: controller.menuController,
                animationController: controller.animationController,
                onAvatarInfoTap: controller.handleAvatarInfoTap,
                isExpandedAvatar: controller.isExpandedAvatar,
                settingsProfileOptions: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  itemBuilder: (context, index) {
                    return SettingsProfileItemBuilder(
                      settingsProfileEnum:
                          controller.getListProfileMobile[index],
                      title: controller.getListProfileMobile[index].getTitle(
                        context,
                      ),
                      settingsProfilePresentation: SettingsProfilePresentation(
                        settingsProfileType: controller
                            .getListProfileMobile[index]
                            .getSettingsProfileType(),
                      ),
                      suffixIcon: controller.getListProfileMobile[index]
                          .getTrailingIcon(),
                      leadingIcon: controller.getListProfileMobile[index]
                          .getLeadingIcon(),
                      textEditingController: controller.getController(
                        controller.getListProfileMobile[index],
                      ),
                      focusNode: controller.getFocusNode(
                        controller.getListProfileMobile[index],
                      ),
                      onChanged: (_) => controller.onDisplayNameChanged(),
                      onSubmitted: (_) => controller.onDisplayNameSubmitted(),
                      onCopyAction: () => controller.copyEventsAction(
                        controller.getListProfileMobile[index],
                      ),
                      canEditDisplayName:
                          capabilities?.canEditDisplayName == true,
                      enableDivider:
                          index != (controller.getListProfileMobile.length - 1),
                    );
                  },
                  separatorBuilder: (context, index) {
                    return const SizedBox(height: 8);
                  },
                  itemCount: controller.getListProfileMobile.length,
                ),
                onImageLoaded: controller.updateMatrixFile,
                currentProfile: profile,
                canEditAvatar: capabilities?.canEditAvatar == true,
              );
            },
          ),
          const WidthPlatformBreakpoint(
            begin: ResponsiveUtils.minDesktopWidth,
          ): SlotLayout.from(
            key: SettingsKeys.profileViewWeb.valueKey,
            builder: (_) {
              return SettingsProfileViewWeb(
                currentProfile: profile,
                settingsProfileUIState: controller.pickAvatarUIState,
                client: client,
                menuChildren: controller.listContextMenuBuilder(
                  context,
                  hasAvatar: hasAvatar,
                ),
                menuController: controller.menuController,
                basicInfoWidget: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemBuilder: (context, index) {
                    return SettingsProfileItemBuilder(
                      settingsProfileEnum:
                          controller.getListProfileBasicInfo[index],
                      title: controller.getListProfileBasicInfo[index].getTitle(
                        context,
                      ),
                      settingsProfilePresentation: SettingsProfilePresentation(
                        settingsProfileType: controller
                            .getListProfileBasicInfo[index]
                            .getSettingsProfileType(),
                      ),
                      suffixIcon: controller.getListProfileBasicInfo[index]
                          .getTrailingIcon(),
                      textEditingController: controller.getController(
                        controller.getListProfileBasicInfo[index],
                      ),
                      focusNode: controller.getFocusNode(
                        controller.getListProfileBasicInfo[index],
                      ),
                      onChanged: (_) => controller.onDisplayNameChanged(),
                      onSubmitted: (_) => controller.onDisplayNameSubmitted(),
                      canEditDisplayName:
                          capabilities?.canEditDisplayName == true,
                    );
                  },
                  separatorBuilder: (context, index) {
                    return const SizedBox(height: 16);
                  },
                  itemCount: controller.getListProfileBasicInfo.length,
                ),
                onImageLoaded: controller.updateMatrixFile,
                workIdentitiesInfoWidget: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemBuilder: (context, index) {
                    return SettingsProfileItemBuilder(
                      settingsProfileEnum:
                          controller.getListProfileWorkIdentitiesInfo[index],
                      title: controller.getListProfileWorkIdentitiesInfo[index]
                          .getTitle(context),
                      settingsProfilePresentation: SettingsProfilePresentation(
                        settingsProfileType: controller
                            .getListProfileWorkIdentitiesInfo[index]
                            .getSettingsProfileType(),
                      ),
                      suffixIcon: controller
                          .getListProfileWorkIdentitiesInfo[index]
                          .getTrailingIcon(),
                      textEditingController: controller.getController(
                        controller.getListProfileWorkIdentitiesInfo[index],
                      ),
                      onCopyAction: () => controller.copyEventsAction(
                        controller.getListProfileWorkIdentitiesInfo[index],
                      ),
                      canEditDisplayName:
                          capabilities?.canEditDisplayName == true,
                    );
                  },
                  separatorBuilder: (context, index) {
                    return const SizedBox(height: 16);
                  },
                  itemCount: controller.getListProfileWorkIdentitiesInfo.length,
                ),
                canEditAvatar: capabilities?.canEditAvatar == true,
              );
            },
          ),
        },
      ),
    );
  }

  Color backgroundColor(ResponsiveUtils responsive, BuildContext context) {
    if (PlatformInfos.isMobile) {
      return Theme.of(context).colorScheme.surface;
    } else {
      return responsive.isDesktopPlatformWide(context)
          ? Theme.of(context).colorScheme.surface
          : LinagoraSysColors.material().onPrimary;
    }
  }
}
