import 'package:flutter/material.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_appbar.dart';
import 'package:twake_chat/widgets/app_bars/header_search_bar_slot.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_style.dart';

class ContactsTabViewStyle {
  static Size preferredSizeAppBar(BuildContext context) =>
      ContactsAppBar.responsiveUtils.isMobile(context)
      ? const Size.fromHeight(
          TwakeAppBarStyle.phoneToolbarHeight + HeaderSearchBarSlot.extent,
        )
      : const Size.fromHeight(120);
  static const double padding = 8.0;

  static const double loadingSpacer = 16;
  static const double avatarSize = 56.0;
}
