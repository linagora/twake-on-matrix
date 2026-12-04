import 'package:dartz/dartz.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/contact/get_contacts_state.dart';
import 'package:twake_chat/pages/new_private_chat/widget/loading_contact_widget.dart';
import 'package:twake_chat/presentation/enum/contacts/warning_contacts_banner_enum.dart';
import 'package:twake_chat/presentation/extensions/value_notifier_custom.dart';
import 'package:twake_chat/presentation/model/contact/get_presentation_contacts_empty.dart';
import 'package:twake_chat/presentation/model/contact/get_presentation_contacts_failure.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact_success.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/new_private_chat/widget/expansion_contact_list_tile.dart';
import 'package:twake_chat/pages/new_private_chat/widget/no_contacts_found.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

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
        SliverList.list(children: _buildResponsiveButtons(context)),
        _sliverContactsList(),
        if (PlatformInfos.isMobile) _sliverPhonebookList(),
      ],
    );
  }

  Widget _sliverContactsList() {
    return ValueListenableBuilder(
      valueListenable: presentationContactsNotifier,
      builder: (context, state, child) {
        return state.fold(
          (failure) {
            final textControllerIsEmpty = textEditingController.text.isEmpty;
            if (PlatformInfos.isDesktop) {
              if (failure is GetPresentationContactsFailure ||
                  failure is GetPresentationContactsEmpty) {
                return SliverToBoxAdapter(
                  child: Column(
                    children: [
                      const SizedBox(height: 12),
                      NoContactsFound(
                        keyword: textControllerIsEmpty
                            ? null
                            : textEditingController.text,
                      ),
                    ],
                  ),
                );
              }
              return child!;
            } else {
              return presentationPhonebookContactNotifier.value.fold((_) {
                if (presentationPhonebookContactNotifier.value.isRight()) {
                  return child!;
                }
                if (failure is GetPresentationContactsFailure ||
                    failure is GetPresentationContactsEmpty) {
                  return SliverToBoxAdapter(
                    child: Column(
                      children: [
                        const SizedBox(height: 12),
                        NoContactsFound(
                          keyword: textControllerIsEmpty
                              ? null
                              : textEditingController.text,
                        ),
                      ],
                    ),
                  );
                }
                return child!;
              }, (success) => child!);
            }
          },
          (success) {
            if (success is ContactsLoading) {
              return const SliverToBoxAdapter(child: LoadingContactWidget());
            }

            if (success is PresentationExternalContactSuccess) {
              if (!PlatformInfos.isDesktop) {
                if (phoneBookFilterSuccess) {
                  return child!;
                }
              }
              return SliverToBoxAdapter(
                child: TwakeInkWell(
                  onTap: () {
                    onContactTap(context, success.contact);
                  },
                  child: ExpansionContactListTile(
                    contact: success.contact,
                    highlightKeyword: textEditingController.text,
                  ),
                ),
              );
            }

            if (success is PresentationContactsSuccess) {
              final contacts = success.contacts;
              if (contacts.isEmpty && textEditingController.text.isNotEmpty) {
                return SliverToBoxAdapter(
                  child: NoContactsFound(
                    keyword: textEditingController.text.isEmpty
                        ? null
                        : textEditingController.text,
                  ),
                );
              }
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
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(16.0),
      child: Padding(
        padding: const EdgeInsets.only(left: 8.0),
        child: Material(
          color: Colors.transparent,
          child: SizedBox(
            height: 56.0,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 16.0),
                  child: Icon(
                    iconData,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                Text(
                  text,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    letterSpacing: -0.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
