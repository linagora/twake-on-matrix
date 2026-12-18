import 'package:dartz/dartz.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/presentation/enum/contacts/warning_contacts_banner_enum.dart';
import 'package:twake_chat/presentation/extensions/value_notifier_custom.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact_success.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/new_private_chat/widget/expansion_contact_list_tile.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/widgets/contacts/people_search_sliver.dart';
import 'package:twake_chat/widgets/avatar/avatar_style.dart';

class ExpansionList extends StatelessWidget {
  final ValueNotifierCustom<Either<Failure, Success>>
  presentationContactsNotifier;
  final ValueNotifierCustom<Either<Failure, Success>>
  presentationPhonebookContactNotifier;
  final Function() goToNewGroupChat;
  final Function() goToNewFeed;
  final Function() goToNewSpace;
  final VoidCallback openSavedMessages;
  final Function(BuildContext context, PresentationContact contact)
  onExternalContactTap;
  final Function(BuildContext context, PresentationContact contact)
  onContactTap;
  final TextEditingController textEditingController;
  final ValueNotifier<WarningContactsBannerState> warningBannerNotifier;
  final Function()? closeContactsWarningBanner;
  final Function()? goToSettingsForPermissionActions;
  final VoidCallback? goToCreateContact;
  final bool phoneBookFilterSuccess;

  const ExpansionList({
    super.key,
    required this.presentationContactsNotifier,
    required this.goToNewGroupChat,
    required this.goToNewFeed,
    required this.goToNewSpace,
    required this.openSavedMessages,
    required this.onExternalContactTap,
    required this.onContactTap,
    required this.textEditingController,
    required this.warningBannerNotifier,
    this.closeContactsWarningBanner,
    this.goToSettingsForPermissionActions,
    required this.presentationPhonebookContactNotifier,
    this.goToCreateContact,
    required this.phoneBookFilterSuccess,
  });

  @override
  Widget build(BuildContext context) {
    return SliverMainAxisGroup(
      slivers: [
        ValueListenableBuilder(
          valueListenable: textEditingController,
          builder: (context, value, _) => SliverList.list(
            children: value.text.trim().isEmpty
                ? _buildResponsiveButtons(context)
                : const [],
          ),
        ),
        ValueListenableBuilder(
          valueListenable: presentationContactsNotifier,
          builder: (context, state, _) => PeopleSearchSliver(
            textEditingController: textEditingController,
            addressBook: state.fold(
              (_) => const [],
              (success) => success is PresentationContactsSuccess
                  ? success.contacts
                  : const [],
            ),
            onTap: (contact) => onContactTap(context, contact),
          ),
        ),
        if (PlatformInfos.isMobile) _sliverPhonebookList(),
      ],
    );
  }

  Widget _sliverPhonebookList() {
    return ValueListenableBuilder(
      valueListenable: presentationPhonebookContactNotifier,
      builder: (context, phonebookContactState, child) {
        return phonebookContactState.fold(
          (failure) {
            return child!;
          },
          (success) {
            if (success is PresentationContactsSuccess) {
              final contacts = success.contacts;
              return SliverList.builder(
                itemCount: contacts.length,
                itemBuilder: (context, index) {
                  if (contacts[index].matrixId != null &&
                      contacts[index].matrixId!.isNotEmpty) {
                    return TwakeInkWell(
                      onTap: () {
                        onContactTap(context, contacts[index]);
                      },
                      child: ExpansionContactListTile(
                        contact: contacts[index],
                        highlightKeyword: textEditingController.text,
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              );
            }
            return child!;
          },
        );
      },
      child: const SliverToBoxAdapter(),
    );
  }

  List<Widget> _buildResponsiveButtons(BuildContext context) {
    if (!getIt.get<ResponsiveUtils>().isSingleColumnLayout(context)) return [];

    return [
      _NewGroupButton(onPressed: goToNewGroupChat),
      _NewFeedButton(onPressed: goToNewFeed),
      _NewSpaceButton(onPressed: goToNewSpace),
      _SavedMessagesButton(onPressed: openSavedMessages),
      if (PlatformInfos.isMobile)
        _CreateContactButton(onPressed: goToCreateContact),
    ];
  }
}

class _IconTextTileButton extends StatelessWidget {
  const _IconTextTileButton({
    required this.context,
    required this.onPressed,
    required this.iconData,
    required this.text,
  });

  final BuildContext context;
  final Function()? onPressed;
  final IconData iconData;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LinagoraAvatarListItem(
      avatar: Container(
        width: AvatarStyle.defaultSize,
        height: AvatarStyle.defaultSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.primaryContainer,
        ),
        child: Icon(iconData, color: colors.onPrimaryContainer),
      ),
      title: text,
      onTap: onPressed,
      showDivider: false,
    );
  }
}

class _NewGroupButton extends StatelessWidget {
  final Function() onPressed;

  const _NewGroupButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return _IconTextTileButton(
      context: context,
      onPressed: onPressed,
      iconData: Icons.supervisor_account_outlined,
      text: L10n.of(context)!.newGroupChat,
    );
  }
}

class _NewFeedButton extends StatelessWidget {
  final Function() onPressed;

  const _NewFeedButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return _IconTextTileButton(
      context: context,
      onPressed: onPressed,
      iconData: Icons.campaign_outlined,
      text: L10n.of(context)!.newFeed,
    );
  }
}

class _NewSpaceButton extends StatelessWidget {
  final Function() onPressed;

  const _NewSpaceButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return _IconTextTileButton(
      context: context,
      onPressed: onPressed,
      iconData: Icons.view_in_ar,
      text: L10n.of(context)!.newSpace,
    );
  }
}

class _SavedMessagesButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _SavedMessagesButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return _IconTextTileButton(
      context: context,
      onPressed: onPressed,
      iconData: Icons.bookmark_outline,
      text: L10n.of(context)!.savedMessagesRoom,
    );
  }
}

class _CreateContactButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const _CreateContactButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return _IconTextTileButton(
      context: context,
      onPressed: onPressed,
      iconData: Icons.person_add_outlined,
      text: L10n.of(context)!.createNewContact,
    );
  }
}
