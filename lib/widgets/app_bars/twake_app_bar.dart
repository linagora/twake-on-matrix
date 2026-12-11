import 'package:twake_chat/widgets/app_bars/twake_app_bar_style.dart';
import 'package:twake_chat/widgets/twake_components/twake_header_account_button.dart';
import 'package:twake_chat/widgets/twake_components/twake_header_style.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';

import '../../pages/contacts_tab/contacts_appbar_style.dart';

/// The header of every page. On a phone it has one look whatever the
/// caller asks: white, [TwakeAppBarStyle.phoneToolbarHeight] high, a centred
/// title and no divider (D42).
class TwakeAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final bool withDivider;
  final BuildContext context;
  final Widget? leading;
  final bool? centerTitle;
  final List<Widget>? actions;

  /// `TwakeAppBarAction`s, on a phone only: they float over the end of the
  /// bar, outside it, so the bar does not clip their shadow.
  final List<Widget> capsuleActions;
  final Color? backgroundColor;
  final double? leadingWidth;
  final bool enableLeftTitle;
  final bool isDialog;
  final Widget? connectionStatusHeaderWidget;

  /// After the title, such as a count.
  final Widget? titleTrailing;

  /// Set on the root tabs: the account avatar leads the bar, except on
  /// desktop, where the rail has its own settings destination.
  final VoidCallback? onOpenSettings;

  const TwakeAppBar({
    super.key,
    required this.title,
    required this.context,
    this.withDivider = false,
    this.leading,
    this.centerTitle,
    this.actions,
    this.capsuleActions = const [],
    this.backgroundColor,
    this.leadingWidth,
    this.enableLeftTitle = false,
    this.isDialog = false,
    this.connectionStatusHeaderWidget,
    this.titleTrailing,
    this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = TwakeAppBarStyle.responsiveUtils.isMobile(context);
    final openSettings = onOpenSettings;
    final accountButton =
        openSettings == null ||
            TwakeAppBarStyle.responsiveUtils.isDesktop(context)
        ? null
        : TwakeHeaderAccountButton(onTap: openSettings);
    final appBar = AppBar(
      backgroundColor: isMobile
          ? LinagoraSysColors.material().onPrimary
          : backgroundColor ?? LinagoraSysColors.material().onPrimary,
      toolbarHeight: TwakeAppBarStyle.toolbarHeight(context),
      centerTitle: centerTitle ?? isMobile,
      automaticallyImplyLeading: false,
      leading: accountButton ?? leading,
      leadingWidth: accountButton != null
          ? TwakeHeaderStyle.accountAvatarLeadingWidth
          : leadingWidth,
      title: isDialog || isMobile
          ? Column(
              children: [
                Padding(
                  padding: centerTitle == true
                      ? EdgeInsets.zero
                      : ContactsAppbarStyle.titlePadding(context),
                  child: _title(
                    TwakeAppBarStyle.titleTextStyle(
                      context,
                      isDialog: isDialog && !isMobile,
                    ),
                  ),
                ),
                if (connectionStatusHeaderWidget != null)
                  connectionStatusHeaderWidget!,
              ],
            )
          : Row(
              children: [
                Padding(
                  padding: enableLeftTitle
                      ? EdgeInsets.zero
                      : const EdgeInsets.only(left: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _title(
                        TwakeAppBarStyle.titleTextStyle(
                          context,
                          isDialog: isDialog,
                        ),
                      ),
                      if (connectionStatusHeaderWidget != null)
                        connectionStatusHeaderWidget!,
                    ],
                  ),
                ),
              ],
            ),
      actions: actions,
      bottom: withDivider && !isMobile
          ? PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(
                height: TwakeAppBarStyle.dividerHeight,
                thickness: TwakeAppBarStyle.dividerthickness,
                color: LinagoraSysColors.material().surface,
              ),
            )
          : null,
    );
    if (!isMobile || capsuleActions.isEmpty) return appBar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        appBar,
        PositionedDirectional(
          end: TwakeAppBarStyle.capsuleEnd,
          bottom: TwakeAppBarStyle.capsuleBottom,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: TwakeAppBarStyle.capsuleSpacing,
            children: capsuleActions,
          ),
        ),
      ],
    );
  }

  Widget _title(TextStyle? style) {
    final trailing = titleTrailing;
    if (trailing == null) return Text(title, style: style);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: TwakeAppBarStyle.titleTrailingSpacing,
      children: [
        Flexible(
          child: Text(title, overflow: TextOverflow.ellipsis, style: style),
        ),
        trailing,
      ],
    );
  }

  @override
  Size get preferredSize =>
      Size.fromHeight(TwakeAppBarStyle.toolbarHeight(context));
}
