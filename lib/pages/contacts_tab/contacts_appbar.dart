import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_appbar_style.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/add_contact/add_contact_dialog.dart';
import 'package:twake_chat/widgets/context_menu_builder_ios_paste_without_permission.dart';
import 'package:twake_chat/pages/dialer/pip/dismiss_keyboard.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/header_search_bar_slot.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_action.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class ContactsAppBar extends StatelessWidget {
  final ValueNotifier<bool> isSearchModeNotifier;
  final FocusNode searchFocusNode;
  final TextEditingController textEditingController;
  final Function()? clearSearchBar;
  final VoidCallback? onOpenSettings;
  static ResponsiveUtils responsiveUtils = getIt.get<ResponsiveUtils>();

  const ContactsAppBar({
    super.key,
    required this.isSearchModeNotifier,
    required this.searchFocusNode,
    required this.textEditingController,
    this.clearSearchBar,
    this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final isPhone = responsiveUtils.isMobile(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TwakeAppBar(
          title: l10n.contacts,
          context: context,
          onOpenSettings: onOpenSettings,
          capsuleActions: [
            if (isPhone)
              TwakeAppBarAction(
                icon: Icons.person_add_alt,
                tooltip: l10n.newContact,
                onPressed: () => showAddContactDialog(context),
              ),
          ],
          actions: [
            if (!isPhone)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 4),
                child: IconButton(
                  tooltip: l10n.newContact,
                  onPressed: () => showAddContactDialog(context),
                  icon: Icon(
                    Icons.person_add_alt,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  padding: const EdgeInsets.all(12),
                ),
              ),
          ],
        ),
        ValueListenableBuilder<bool>(
          valueListenable: isSearchModeNotifier,
          builder: (context, isSearchMode, child) {
            final field = LinagoraSearchBar(
              controller: textEditingController,
              focusNode: searchFocusNode,
              hintText: l10n.search,
              clearTooltip: l10n.clear,
              contextMenuBuilder: mobileTwakeContextMenuBuilder,
              onTapOutside: (_) => dismissKeyboard(context),
            );
            if (isPhone) return HeaderSearchBarSlot(child: field);
            return Container(
              color: Theme.of(context).colorScheme.surfaceContainerLowest,
              height: ContactsAppbarStyle.textFieldHeight,
              padding: ContactsAppbarStyle.searchFieldPadding,
              alignment: Alignment.center,
              child: field,
            );
          },
        ),
      ],
    );
  }
}
