import 'package:twake_chat/pages/settings_dashboard/settings/settings_view_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class SettingsItemBuilder extends ConsumerWidget {
  final String title;
  final Color? titleColor;
  final Color? leadingIconColor;
  final IconData? leading;
  final Widget? leadingWidget;
  final VoidCallback onTap;
  final bool isHideTrailingIcon;
  final bool isSelected;
  final String? subtitle;
  final TextStyle? subtitleStyle;
  final Color? subtitleColor;
  final Widget? trailingWidget;
  final double? height;

  const SettingsItemBuilder({
    super.key,
    required this.title,
    this.leading,
    required this.onTap,
    this.isHideTrailingIcon = false,
    this.isSelected = false,
    this.leadingIconColor,
    this.titleColor,
    this.subtitleStyle,
    this.leadingWidget,
    this.subtitle,
    this.subtitleColor,
    this.trailingWidget,
    this.height,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = ref.watch(
      displayPreferencesProvider.select(
        (preferences) => preferences.density == ChatListDensity.compact,
      ),
    );
    return TwakeInkWell(
      isSelected: isSelected,
      onTap: onTap,
      key: key,
      child: SizedBox(
        height:
            height ??
            (compact
                ? SettingsViewStyle.settingsItemHeightCompact
                : SettingsViewStyle.settingsItemHeight),
        child: Padding(
          padding: compact
              ? SettingsViewStyle.itemBuilderPaddingCompact
              : SettingsViewStyle.itemBuilderPadding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Padding(
                padding: SettingsViewStyle.leadingItemBuilderPadding,
                child:
                    leadingWidget ??
                    Icon(
                      leading,
                      size: SettingsViewStyle.iconSize,
                      color: leadingIconColor,
                    ),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context)
                                .extension<LinagoraTextThemeExtension>()!
                                .bodyMedium2
                                .copyWith(color: titleColor),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                subtitle!,
                                style:
                                    subtitleStyle ??
                                    Theme.of(
                                      context,
                                    ).textTheme.bodyMedium?.copyWith(
                                      color:
                                          subtitleColor ??
                                          LinagoraRefColors.material()
                                              .tertiary[30],
                                    ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!isHideTrailingIcon)
                      trailingWidget ??
                          Icon(
                            Icons.chevron_right_outlined,
                            size: SettingsViewStyle.iconSize,
                            color: LinagoraRefColors.material().tertiary[30],
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
