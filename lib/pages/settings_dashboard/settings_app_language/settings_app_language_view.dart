import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/pages/settings_dashboard/common_settings_link.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_app_language/settings_app_language.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile_user_info_provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_app_language/settings_app_language_view_style.dart';
import 'package:twake_chat/presentation/extensions/localizations/locale_extension.dart';
import 'package:twake_chat/utils/extension/string_extension.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_style.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class SettingsAppLanguageView extends StatelessWidget {
  final SettingsAppLanguageController controller;
  final ResponsiveUtils responsiveUtils = ResponsiveUtils();

  SettingsAppLanguageView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LinagoraSysColors.material().onPrimary,
      appBar: TwakeAppBar(
        title: L10n.of(context)!.appLanguage,
        context: context,
        leading: responsiveUtils.isMobile(context)
            ? Padding(
                padding: TwakeAppBarStyle.leadingIconPadding,
                child: IconButton(
                  tooltip: L10n.of(context)!.back,
                  icon: const Icon(Icons.arrow_back_ios),
                  onPressed: () => context.pop(),
                  iconSize: TwakeAppBarStyle.leadingIconSize,
                ),
              )
            : const SizedBox.shrink(),
        centerTitle: true,
        withDivider: true,
      ),
      body: SingleChildScrollView(
        padding: SettingsAppLanguageViewStyle.paddingBody,
        physics: const ClampingScrollPhysics(),
        child: ValueListenableBuilder(
          valueListenable: controller.sharedLocale,
          builder: (context, sharedLocale, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sharedLocale != null)
                _CommonSettingsNotice(onOpen: controller.openCommonSettings),
              ListView.separated(
                padding: SettingsAppLanguageViewStyle.paddingListItems,
                shrinkWrap: true,
                itemBuilder: (context, index) {
                  return ValueListenableBuilder(
                    valueListenable: controller.currentLocale,
                    builder: (context, locale, child) {
                      return ListTile(
                        enabled: sharedLocale == null,
                        splashColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            SettingsAppLanguageViewStyle.borderRadius,
                          ),
                        ),
                        title: Text(
                          controller.supportedLocales[index]
                              .getLanguageNameByCurrentLocale(context)
                              .capitalize(),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: sharedLocale == null
                                    ? null
                                    : Theme.of(context).disabledColor,
                              ),
                        ),
                        subtitle: Text(
                          controller.supportedLocales[index]
                              .getSourceLanguageName(),
                          style: Theme.of(context).textTheme.bodySmall!
                              .copyWith(
                                color: LinagoraRefColors.material().neutral[40],
                              ),
                        ),
                        trailing:
                            controller.supportedLocales[index].languageCode ==
                                locale.languageCode
                            ? Icon(
                                Icons.check,
                                color: Theme.of(context).colorScheme.secondary,
                                size: SettingsAppLanguageViewStyle.iconSize,
                              )
                            : null,
                        onTap: () {
                          controller.changeLanguage(
                            controller.supportedLocales[index],
                          );
                        },
                      );
                    },
                  );
                },
                separatorBuilder: (context, index) => const Divider(),
                itemCount: controller.supportedLocales.length,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommonSettingsNotice extends ConsumerWidget {
  const _CommonSettingsNotice({required this.onOpen});

  final void Function(String url) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final userId = ref.watch(activeMatrixClientProvider)?.userID;
    final url = commonSettingsLink(
      information: ref
          .watch(loginHomeserverSummaryProvider)
          ?.appTwakeInformation
          ?.commonSettingsInformation,
      userId: userId,
      workplaceFqdn: userId == null
          ? null
          : ref
                .watch(settingsProfileUserInfoProvider(userId))
                .value
                ?.workplaceFqdn,
    );
    return Padding(
      padding: SettingsAppLanguageViewStyle.paddingNotice,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.appLanguageFromCommonSettings,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: LinagoraRefColors.material().neutral[40],
            ),
          ),
          if (url != null)
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => onOpen(url),
              child: Text(l10n.openCommonSettings),
            ),
        ],
      ),
    );
  }
}
