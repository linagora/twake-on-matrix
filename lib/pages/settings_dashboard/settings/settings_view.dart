import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_item_builder.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_view_style.dart';
import 'package:twake_chat/presentation/enum/settings/settings_enum.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/avatar/avatar_style.dart';
import 'package:twake_chat/widgets/default_touch_slop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/providers/twake_supported_provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

import 'settings.dart';

class SettingsView extends ConsumerWidget {
  final SettingsController controller;
  final String mxid;
  final String fallbackDisplayName;
  final Widget? bottomNavigationBar;
  static final responsiveUtils = getIt.get<ResponsiveUtils>();

  const SettingsView(
    this.controller, {
    super.key,
    required this.mxid,
    required this.fallbackDisplayName,
    this.bottomNavigationBar,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final sysColor = LinagoraSysColors.material();
    final refColorTertiary30 = LinagoraRefColors.material().tertiary[30];
    final theme = Theme.of(context);
    final appbarTheme = theme.appBarTheme;
    final textTheme = theme.textTheme;
    final compact = ref.watch(
      displayPreferencesProvider.select(
        (preferences) => preferences.density == ChatListDensity.compact,
      ),
    );
    final colorScheme = theme.colorScheme;

    return Scaffold(
      extendBody: true,
      backgroundColor: sysColor.onPrimary,
      appBar: TwakeAppBar(
        title: l10n.settings,
        withDivider: responsiveUtils.isMobile(context),
        context: context,
      ),
      bottomNavigationBar: bottomNavigationBar,
      body: DefaultTouchSlop(
        child: ListTileTheme(
          iconColor: colorScheme.onSurface,
          child: ListView(
            key: SettingsKeys.listViewContent.key,
            children: <Widget>[
              Padding(
                padding: SettingsViewStyle.bodySettingsScreenPadding,
                child: Material(
                  borderRadius: .circular(SettingsViewStyle.borderRadius),
                  clipBehavior: .hardEdge,
                  color:
                      controller.optionsSelectNotifier.value ==
                          SettingEnum.profile
                      ? colorScheme.secondaryContainer
                      : sysColor.onPrimary,
                  child: InkWell(
                    onTap: controller.goToSettingsProfile,
                    child: Padding(
                      padding: SettingsViewStyle.itemBuilderPadding,
                      child: Row(
                        children: [
                          // The initials come from the display name, so the
                          // avatar follows both notifiers.
                          ListenableBuilder(
                            listenable: Listenable.merge([
                              controller.avatarUriNotifier,
                              controller.displayNameNotifier,
                            ]),
                            builder: (context, _) {
                              final avatarUrl =
                                  controller.avatarUriNotifier.value;
                              return Padding(
                                padding: SettingsViewStyle.avatarPadding,
                                child: Material(
                                  elevation:
                                      appbarTheme.scrolledUnderElevation ?? 4,
                                  shadowColor: appbarTheme.shadowColor,
                                  shape: RoundedRectangleBorder(
                                    side: BorderSide(color: theme.dividerColor),
                                    borderRadius: .circular(
                                      AvatarStyle.defaultSize,
                                    ),
                                  ),
                                  child: Avatar(
                                    mxContent: avatarUrl,
                                    name:
                                        controller.displayNameNotifier.value ??
                                        fallbackDisplayName,
                                    size: AvatarStyle.defaultSize,
                                    fontSize: SettingsViewStyle.fontSizeAvatar,
                                  ),
                                ),
                              );
                            },
                          ),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: .spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: .center,
                                    crossAxisAlignment: .start,
                                    children: [
                                      ValueListenableBuilder(
                                        valueListenable:
                                            controller.displayNameNotifier,
                                        builder: (context, displayName, _) {
                                          return Text(
                                            displayName ?? fallbackDisplayName,
                                            style: textTheme.titleLarge
                                                ?.copyWith(
                                                  color: colorScheme.onSurface,
                                                ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          );
                                        },
                                      ),
                                      Text(
                                        mxid,
                                        style: textTheme.labelLarge?.copyWith(
                                          color: refColorTertiary30,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_outlined,
                                  size: SettingsViewStyle.iconSize,
                                  color: refColorTertiary30,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: SettingsViewStyle.profileItemDividerPadding(context),
                child: Divider(
                  color: LinagoraStateLayer(sysColor.surfaceTint).opacityLayer3,
                  thickness: SettingsViewStyle.settingsItemDividerThickness,
                  height: SettingsViewStyle.settingsItemDividerHeight,
                ),
              ),
              if (!ref.watch(twakeSupportedProvider))
                ListenableBuilder(
                  listenable: Listenable.merge([
                    controller.showChatBackupSwitch,
                    controller.backupStateLoading,
                  ]),
                  builder: (_, child) {
                    final backUpAvailable =
                        controller.showChatBackupSwitch.value;
                    // Still checking: show the loading tile, not an off switch.
                    if (backUpAvailable == null &&
                        controller.backupStateLoading.value) {
                      return child!;
                    }
                    return SwitchListTile(
                      controlAffinity: .trailing,
                      contentPadding: SettingsViewStyle.backupSwitchPadding,
                      value: backUpAvailable == false,
                      secondary: const Icon(Icons.backup_outlined),
                      title: Text(l10n.chatBackup),
                      // Unknown state: no action, a tap must not confirm that
                      // the backup is enabled.
                      onChanged: backUpAvailable == null
                          ? null
                          : controller.firstRunBootstrapAction,
                    );
                  },
                  child: ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: Text(l10n.chatBackup),
                    trailing: const CircularProgressIndicator.adaptive(),
                  ),
                ),
              Column(
                children: controller.getListSettingItem.map((SettingEnum item) {
                  return Column(
                    children: [
                      Padding(
                        padding: SettingsViewStyle.bodySettingsScreenPadding,
                        child: SettingsItemBuilder(
                          key: Key(item.name),
                          title: item.titleSettings(context),
                          titleColor: item.titleColor(context),
                          leading: item.iconLeading(),
                          onTap: () => controller.onClickToSettingsItem(item),
                          isHideTrailingIcon: item.isHideTrailingIcon,
                          leadingIconColor: item.iconColor(context),
                          isSelected: controller.optionSelected(item),
                          compact: compact,
                        ),
                      ),
                      item.index == SettingEnum.deleteAccount.index
                          ? const SizedBox()
                          : Padding(
                              padding:
                                  SettingsViewStyle.settingsItemDividerPadding(),
                              child: Divider(
                                color: LinagoraStateLayer(
                                  sysColor.surfaceTint,
                                ).opacityLayer3,
                                thickness: SettingsViewStyle
                                    .settingsItemDividerThickness,
                                height:
                                    SettingsViewStyle.settingsItemDividerHeight,
                              ),
                            ),
                    ],
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
