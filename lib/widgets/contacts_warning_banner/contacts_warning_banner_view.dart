import 'package:twake_chat/presentation/enum/contacts/warning_contacts_banner_enum.dart';
import 'package:twake_chat/widgets/contacts_warning_banner/contacts_warning_banner_style.dart';
import 'package:twake_chat/widgets/twake_components/twake_text_button.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class ContactsWarningBannerView extends StatelessWidget {
  final ValueNotifier<WarningContactsBannerState> warningBannerNotifier;
  final bool isShowMargin;
  final Function()? closeContactsWarningBanner;
  final Function()? goToSettingsForPermissionActions;

  const ContactsWarningBannerView({
    super.key,
    required this.warningBannerNotifier,
    this.isShowMargin = true,
    this.closeContactsWarningBanner,
    this.goToSettingsForPermissionActions,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: warningBannerNotifier,
      builder: (context, state, child) {
        if (state == WarningContactsBannerState.display) {
          final l10n = L10n.of(context)!;
          final colors = Theme.of(context).colorScheme;
          return Container(
            margin: isShowMargin
                ? ContactsWarningBannerStyle.marginWarningBanner
                : null,
            padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: const BorderRadius.all(
                Radius.circular(ContactsWarningBannerStyle.borderWarningBanner),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.contacts_outlined, size: 20, color: colors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.findPhoneContacts,
                    style: LinagoraTextStyle.material().bodyMedium2.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
                TwakeTextButton(
                  message: l10n.allow,
                  onTap: goToSettingsForPermissionActions,
                  borderHover:
                      ContactsWarningBannerStyle.borderHoverButtonWaningBanner,
                  styleMessage: LinagoraTextStyle.material().labelLarge
                      .copyWith(color: colors.primary),
                ),
                IconButton(
                  tooltip: l10n.close,
                  iconSize: 18,
                  color: colors.onSurface,
                  icon: const Icon(Icons.close),
                  onPressed: closeContactsWarningBanner,
                ),
              ],
            ),
          );
        }
        return child!;
      },
      child: const SizedBox.shrink(),
    );
  }
}
