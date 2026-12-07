import 'package:twake_chat/config/first_column_inner_routes.dart';
import 'package:twake_chat/pages/dialer/pip/dismiss_keyboard.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_action.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_style.dart';
import 'package:twake_chat/widgets/context_menu_builder_ios_paste_without_permission.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:twake_chat/widgets/app_bars/searchable_app_bar_style.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class SearchableAppBar extends StatelessWidget {
  final ValueNotifier<bool> searchModeNotifier;
  final bool displayBackButton;
  final FocusNode focusNode;
  final String title;
  final String? hintText;
  final TextEditingController textEditingController;
  final Function() openSearchBar;
  final Function() closeSearchBar;
  final double? toolbarHeight;
  final bool isFullScreen;

  const SearchableAppBar({
    super.key,
    required this.searchModeNotifier,
    required this.title,
    this.hintText,
    required this.focusNode,
    required this.textEditingController,
    required this.openSearchBar,
    required this.closeSearchBar,
    this.toolbarHeight,
    this.isFullScreen = true,
    this.displayBackButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: toolbarHeight,
      bottom: isFullScreen
          ? null
          : PreferredSize(
              preferredSize: const Size(double.infinity, 4),
              child: Container(
                color: LinagoraStateLayer(
                  LinagoraSysColors.material().surfaceTint,
                ).opacityLayer1,
                height: 1,
              ),
            ),
      backgroundColor: LinagoraSysColors.material().onPrimary,
      title: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isFullScreen) SearchableAppBarStyle.paddingTitleFullScreen,
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isFullScreen) ...[
                  TwakeIconButton(
                    icon: Icons.arrow_back_ios,
                    onTap: () {
                      if (!FirstColumnInnerRoutes.instance
                          .goRouteAvailableInFirstColumn()) {
                        Navigator.of(context).maybePop();
                      } else {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        } else {
                          const RoomsRoute().go(context);
                        }
                      }
                    },
                    tooltip: l10n.back,
                    paddingAll: 8.0,
                    margin: const EdgeInsets.symmetric(horizontal: 8.0),
                  ),
                ] else ...[
                  const SizedBox(width: 56.0),
                ],
                Expanded(
                  child: ValueListenableBuilder(
                    valueListenable: searchModeNotifier,
                    builder: (context, searchModeNotifier, child) {
                      if (searchModeNotifier) {
                        return _searchBar(
                          context,
                          onClear: closeSearchBar,
                          clearTooltip: l10n.close,
                        );
                      }
                      return GestureDetector(
                        onTap: isFullScreen ? openSearchBar : null,
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: TwakeAppBarStyle.titleTextStyle(context),
                        ),
                      );
                    },
                  ),
                ),
                if (isFullScreen) ...[
                  ValueListenableBuilder(
                    valueListenable: searchModeNotifier,
                    builder: (context, isSearchModeEnabled, child) {
                      if (isSearchModeEnabled) {
                        return SearchableAppBarStyle.searchBarEndGap;
                      }
                      return Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: TwakeAppBarStyle.capsuleEnd,
                        ),
                        child: TwakeAppBarAction(
                          icon: Icons.search,
                          tooltip: l10n.search,
                          onPressed: openSearchBar,
                        ),
                      );
                    },
                  ),
                ] else ...[
                  if (displayBackButton)
                    TwakeIconButton(
                      onTap: () => Navigator.of(context).pop(),
                      tooltip: l10n.close,
                      icon: Icons.close,
                      paddingAll: SearchableAppBarStyle.closeButtonPaddingAll,
                      margin: SearchableAppBarStyle.closeButtonMargin,
                    )
                  else
                    Container(
                      width: SearchableAppBarStyle.closeButtonPlaceholderWidth,
                      height: SearchableAppBarStyle.closeButtonPlaceholderWidth,
                      padding: const EdgeInsets.all(
                        SearchableAppBarStyle.closeButtonPaddingAll,
                      ),
                      margin: SearchableAppBarStyle.closeButtonMargin,
                      child: const SizedBox.shrink(),
                    ),
                ],
              ],
            ),
            if (!isFullScreen)
              Divider(
                height: 1,
                color: LinagoraStateLayer(
                  LinagoraSysColors.material().surfaceTint,
                ).opacityLayer3,
              ),
            if (!isFullScreen)
              Padding(
                padding: SearchableAppBarStyle.textFieldWebPadding,
                child: _searchBar(context),
              ),
          ],
        ),
      ),
    );
  }

  Widget _searchBar(
    BuildContext context, {
    VoidCallback? onClear,
    String? clearTooltip,
  }) {
    final l10n = L10n.of(context)!;
    return LinagoraSearchBar(
      controller: textEditingController,
      focusNode: focusNode,
      autofocus: true,
      hintText: hintText ?? l10n.search,
      clearTooltip: clearTooltip ?? l10n.clear,
      onClear: onClear,
      contextMenuBuilder: mobileTwakeContextMenuBuilder,
      onTapOutside: (_) => dismissKeyboard(context),
    );
  }
}
