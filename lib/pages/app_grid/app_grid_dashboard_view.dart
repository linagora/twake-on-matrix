import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/pages/app_grid/app_grid_applications_provider.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard_overlay.dart';
import 'package:twake_chat/pages/app_grid/app_grid_dashboard_view_style.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/extension/value_notifier_extension.dart';
import 'package:twake_chat/utils/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_portal/flutter_portal.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class AppGridDashboardView extends ConsumerWidget {
  final AppGridDashboardState dashboard;

  const AppGridDashboardView({super.key, required this.dashboard});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final linagoraApplications = ref.watch(appGridApplicationsProvider).value;
    return Align(
      alignment: Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (AppConfig.supportUrl.isNotEmpty)
            TapRegion(
              behavior: HitTestBehavior.opaque,
              onTapInside: (_) {
                UrlLauncher(
                  context,
                  url: AppConfig.supportUrl,
                ).openUrlInAppBrowser();
              },
              onTapOutside: (_) {
                dashboard.hoverColorAppHelp.value = Colors.transparent;
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => dashboard.hoverColorAppHelp.value =
                    TwakeUiColors.of(context).action.hover,
                onExit: (_) {
                  dashboard.hoverColorAppHelp.value = Colors.transparent;
                },
                child: TooltipVisibility(
                  visible: true,
                  child: Tooltip(
                    key: const ValueKey('AppHelpTooltip'),
                    message: L10n.of(context)!.help,
                    showDuration: const Duration(seconds: 1),
                    waitDuration: const Duration(seconds: 1),
                    child: ValueListenableBuilder(
                      valueListenable: dashboard.hoverColorAppHelp,
                      builder: (context, color, _) {
                        return Container(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: AppGridDashboardViewStyle
                                .appGridIconBorderRadius,
                          ),
                          padding: AppGridDashboardViewStyle.appGridIconPadding,
                          child: SvgPicture.asset(
                            Assets.configurations.icons.icTwakeSupport.path,
                            width:
                                AppGridDashboardViewStyle.sizeIcSupportButton,
                            height:
                                AppGridDashboardViewStyle.sizeIcSupportButton,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ValueListenableBuilder(
            valueListenable: dashboard.isOpenAppGridDashboardNotifier,
            builder: (context, isOpenAppGridDashboard, _) {
              return TapRegion(
                key: const ValueKey('AppGridButton'),
                behavior: HitTestBehavior.opaque,
                onTapInside: (_) {
                  dashboard.isOpenAppGridDashboardNotifier.toggle();
                },
                onTapOutside: (_) {
                  dashboard.hideAppGridDashboard();
                  dashboard.hoverColorAppGrid.value = Colors.transparent;
                },
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => dashboard.hoverColorAppGrid.value =
                      TwakeUiColors.of(context).action.hover,
                  onExit: (_) {
                    if (!isOpenAppGridDashboard) {
                      dashboard.hoverColorAppGrid.value = Colors.transparent;
                    }
                  },
                  child: ValueListenableBuilder(
                    valueListenable: dashboard.hoverColorAppGrid,
                    builder: (context, color, child) {
                      return PortalTarget(
                        portalFollower: const SizedBox(
                          width: AppGridDashboardViewStyle.sizIcAppGrid,
                        ),
                        visible: isOpenAppGridDashboard,
                        child: PortalTarget(
                          anchor: const Aligned(
                            follower: Alignment.topRight,
                            target: Alignment.bottomRight,
                          ),
                          portalFollower: linagoraApplications == null
                              ? const SizedBox.shrink()
                              : AppGridDashboardOverlay(linagoraApplications),
                          visible: isOpenAppGridDashboard,
                          child: Container(
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: AppGridDashboardViewStyle
                                  .appGridIconBorderRadius,
                            ),
                            padding:
                                AppGridDashboardViewStyle.appGridIconPadding,
                            child: SvgPicture.asset(
                              Assets.images.icApplicationGrid.path,
                              width: AppGridDashboardViewStyle.sizIcAppGrid,
                              height: AppGridDashboardViewStyle.sizIcAppGrid,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
