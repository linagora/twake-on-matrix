import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_item_builder.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_view_style.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/widgets/private_receipts_tile.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/beautify_string_extension.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_style.dart';
import 'package:twake_chat/widgets/layouts/max_width_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

import 'settings_security.dart';

class SettingsSecurityView extends ConsumerWidget {
  final SettingsSecurityController controller;
  final responsive = getIt.get<ResponsiveUtils>();

  SettingsSecurityView(this.controller, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(matrixClientProvider);
    final l10n = L10n.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final refColorTertiary30 = LinagoraRefColors.material().tertiary[30];
    final sysColor = LinagoraSysColors.material();
    final linagoraTextStyleBodyMedium = Theme.of(context).textTheme.bodyMedium!;

    return Scaffold(
      backgroundColor: sysColor.onPrimary,
      appBar: TwakeAppBar(
        title: l10n.security,
        context: context,
        centerTitle: true,
        withDivider: true,
        leading: responsive.isMobile(context)
            ? Padding(
                padding: TwakeAppBarStyle.leadingIconPadding,
                child: IconButton(
                  tooltip: l10n.back,
                  icon: const Icon(Icons.arrow_back_ios),
                  onPressed: context.pop,
                  iconSize: TwakeAppBarStyle.leadingIconSize,
                ),
              )
            : const SizedBox.shrink(),
      ),
      body: ListTileTheme(
        // TODO: remove when the color scheme is updated
        iconColor: colorScheme.onSurface,
        child: MaxWidthBody(
          withScrolling: true,
          child: Column(
            children: [
              Column(
                children: [
                  Padding(
                    padding: SettingsViewStyle.bodySettingsScreenPadding,
                    child: SettingsItemBuilder(
                      key: SettingsKeys.contactsVisibilityItem.key,
                      title: l10n.contactsVisibility,
                      titleColor: colorScheme.onSurface,
                      subtitle: l10n.whoCanFindMeByMyContacts,
                      leading: Icons.phone_outlined,
                      leadingIconColor: refColorTertiary30,
                      onTap: () {
                        const SecurityContactsVisibilityRoute().push(context);
                      },
                    ),
                  ),
                  Padding(
                    padding: SettingsViewStyle.settingsItemDividerPadding(),
                    child: Divider(
                      color: LinagoraStateLayer(
                        sysColor.surfaceTint,
                      ).opacityLayer3,
                      thickness: SettingsViewStyle.settingsItemDividerThickness,
                      height: SettingsViewStyle.settingsItemDividerHeight,
                    ),
                  ),
                  Padding(
                    padding: SettingsViewStyle.bodySettingsScreenPadding,
                    child: ValueListenableBuilder(
                      valueListenable: controller.ignoredUsersNotifier,
                      builder: (context, ignoredUsers, _) {
                        return SettingsItemBuilder(
                          title: l10n.blockedUsers,
                          titleColor: colorScheme.onSurface,
                          subtitle: ignoredUsers.isEmpty
                              ? null
                              : ignoredUsers.length.toString(),
                          leadingWidget: SvgPicture.asset(
                            Assets.images.icFrontHand.path,
                            colorFilter: ColorFilter.mode(
                              refColorTertiary30 ?? sysColor.onSurface,
                              BlendMode.srcIn,
                            ),
                          ),
                          onTap: () {
                            if (ignoredUsers.isNotEmpty) {
                              const SecurityBlockedUsersRoute().push(context);
                            }
                          },
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: SettingsViewStyle.settingsItemDividerPadding(),
                    child: Divider(
                      color: LinagoraStateLayer(
                        sysColor.surfaceTint,
                      ).opacityLayer3,
                      thickness: SettingsViewStyle.settingsItemDividerThickness,
                      height: SettingsViewStyle.settingsItemDividerHeight,
                    ),
                  ),
                  Padding(
                    padding: SettingsViewStyle.bodySettingsScreenPadding,
                    child: const PrivateReceiptsTile(),
                  ),
                  Padding(
                    padding: SettingsViewStyle.settingsItemDividerPadding(),
                    child: Divider(
                      color: LinagoraStateLayer(
                        sysColor.surfaceTint,
                      ).opacityLayer3,
                      thickness: SettingsViewStyle.settingsItemDividerThickness,
                      height: SettingsViewStyle.settingsItemDividerHeight,
                    ),
                  ),
                ],
              ),
              // Recovery Key section - fetched from ToM server
              FutureBuilder<String?>(
                future: controller.recoveryKeyFuture,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    if (snapshot.connectionState == ConnectionState.done) {
                      return SizedBox.shrink(
                        key: SettingsKeys.recoveryKeyUnavailable.key,
                      );
                    }
                    return const SizedBox.shrink();
                  }
                  return Column(
                    children: [
                      Padding(
                        padding: SettingsViewStyle.bodySettingsScreenPadding,
                        child: SettingsItemBuilder(
                          key: SettingsKeys.recoveryKeyItem.key,
                          title: l10n.recoveryKey,
                          titleColor: colorScheme.onSurface,
                          subtitle: '\u2022' * 32,
                          subtitleSemanticsLabel: '',
                          subtitleStyle: linagoraTextStyleBodyMedium.copyWith(
                            color: refColorTertiary30,
                            letterSpacing: 2,
                          ),
                          leadingWidget: SvgPicture.asset(
                            Assets.images.icRecoveryKey.path,
                            colorFilter: ColorFilter.mode(
                              refColorTertiary30 ?? sysColor.onSurface,
                              BlendMode.srcIn,
                            ),
                          ),
                          trailingWidget: TwakeIconButton(
                            key: SettingsKeys.recoveryKeyCopyButton.key,
                            tooltip: l10n.copyRecoveryKey,
                            onTap: controller.copyRecoveryKey,
                            icon: Icons.content_copy,
                            padding: EdgeInsets.zero,
                          ),
                          onTap: controller.copyRecoveryKey,
                        ),
                      ),
                      Padding(
                        padding: SettingsViewStyle.settingsItemDividerPadding(),
                        child: Divider(
                          color: LinagoraStateLayer(
                            sysColor.surfaceTint,
                          ).opacityLayer3,
                          thickness:
                              SettingsViewStyle.settingsItemDividerThickness,
                          height: SettingsViewStyle.settingsItemDividerHeight,
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (client.encryption != null) ...{
                if (PlatformInfos.isMobile)
                  Column(
                    children: [
                      Padding(
                        padding: SettingsViewStyle.bodySettingsScreenPadding,
                        child: SettingsItemBuilder(
                          title: l10n.appLock,
                          titleColor: colorScheme.onSurface,
                          leading: Icons.lock_outlined,
                          onTap: controller.setAppLockAction,
                          leadingIconColor: refColorTertiary30,
                        ),
                      ),
                      Padding(
                        padding: SettingsViewStyle.settingsItemDividerPadding(),
                        child: Divider(
                          color: LinagoraStateLayer(
                            sysColor.surfaceTint,
                          ).opacityLayer3,
                          thickness:
                              SettingsViewStyle.settingsItemDividerThickness,
                          height: SettingsViewStyle.settingsItemDividerHeight,
                        ),
                      ),
                    ],
                  ),
                Padding(
                  padding: SettingsViewStyle.bodySettingsScreenPadding,
                  child: SettingsItemBuilder(
                    height: 116,
                    title: l10n.yourPublicKey,
                    titleColor: colorScheme.onSurface,
                    subtitle: client.fingerprintKey.beautified,
                    subtitleStyle: linagoraTextStyleBodyMedium.copyWith(
                      color: refColorTertiary30,
                      fontFamily: 'monospace',
                    ),
                    leading: Icons.notifications_outlined,
                    onTap: controller.copyPublicKey,
                    leadingIconColor: refColorTertiary30,
                    trailingWidget: TwakeIconButton(
                      tooltip: l10n.copyPublicKey,
                      onTap: controller.copyPublicKey,
                      icon: Icons.content_copy,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ),
              },
            ],
          ),
        ),
      ),
    );
  }
}
