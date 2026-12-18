import 'package:twake_chat/domain/app_state/contact/get_contacts_state.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/pages/contacts_tab/empty_contacts_body.dart';
import 'package:twake_chat/pages/new_group/contacts_selection.dart';
import 'package:twake_chat/pages/new_group/contacts_selection_view_style.dart';
import 'package:twake_chat/pages/new_group/widget/contact_item.dart';
import 'package:twake_chat/pages/new_group/widget/contacts_selection_list_style.dart';
import 'package:twake_chat/pages/new_group/widget/selected_participants_list.dart';
import 'package:twake_chat/pages/new_private_chat/widget/loading_contact_widget.dart';
import 'package:twake_chat/pages/new_private_chat/widget/no_contacts_found.dart';
import 'package:twake_chat/presentation/model/contact/get_presentation_contacts_empty.dart';
import 'package:twake_chat/presentation/model/contact/get_presentation_contacts_failure.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact_success.dart';
import 'package:twake_chat/presentation/model/search/presentation_search.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/app_bars/searchable_app_bar.dart';
import 'package:twake_chat/widgets/contacts_warning_banner/contacts_warning_banner_view.dart';
import 'package:twake_chat/widgets/sliver_expandable_list.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/widgets/contacts/people_search_sliver.dart';
import 'package:twake_chat/widgets/contacts/selected_people_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_text_button.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

class ContactsSelectionView extends StatelessWidget {
  final ContactsSelectionController controller;
  final bool bannedHighlight;
  final Room? room;

  const ContactsSelectionView(
    this.controller, {
    super.key,
    this.bannedHighlight = false,
    this.room,
  });

  @override
  Widget build(BuildContext context) {
    final child = Scaffold(
      backgroundColor: LinagoraSysColors.material().onPrimary,
      appBar: PreferredSize(
        preferredSize: controller.isFullScreen
            ? ContactsSelectionViewStyle.preferredSize(context)
            : ContactsSelectionViewStyle.maxPreferredSize(context),
        child: SearchableAppBar(
          toolbarHeight: ContactsSelectionViewStyle.maxToolbarHeight(context),
          focusNode: controller.searchFocusNode,
          title: controller.getTitle(context),
          searchModeNotifier: controller.isSearchModeNotifier,
          hintText: controller.getHintText(context),
          textEditingController: controller.textEditingController,
          openSearchBar: controller.openSearchBar,
          closeSearchBar: controller.closeSearchBar,
          isFullScreen: controller.isFullScreen,
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ValueListenableBuilder<bool>(
              valueListenable: controller
                  .selectedContactsMapNotifier
                  .haveSelectedContactsNotifier,
              builder: (context, haveSelectedContact, child) {
                return child!;
              },
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: ContactsWarningBannerView(
                      warningBannerNotifier: controller.warningBannerNotifier,
                      closeContactsWarningBanner:
                          controller.closeContactsWarningBanner,
                      goToSettingsForPermissionActions: () =>
                          controller.displayContactPermissionDialog(context),
                    ),
                  ),
                  if (controller.isFullScreen) ...[
                    SliverToBoxAdapter(
                      child: SelectedPeopleBar(
                        selection: controller.selectedContactsMapNotifier,
                      ),
                    ),
                    ListenableBuilder(
                      listenable: Listenable.merge([
                        controller.selectedContactsMapNotifier,
                        controller.presentationContactNotifier,
                      ]),
                      builder: (context, _) => PeopleSearchSliver(
                        textEditingController: controller.textEditingController,
                        addressBook: controller
                            .presentationContactNotifier
                            .value
                            .fold(
                              (_) => const [],
                              (success) =>
                                  success is PresentationContactsSuccess
                                  ? success.contacts
                                  : const [],
                            ),
                        isSelected: (matrixId) => controller
                            .selectedContactsMapNotifier
                            .contactsList
                            .any((c) => c.matrixId == matrixId),
                        isDisabled: controller.disabledContactIds.contains,
                        isBanned: _isBanned,
                        onTap: (contact) => _onPersonTap(context, contact),
                      ),
                    ),
                  ] else ...[
                    SliverToBoxAdapter(
                      child: SelectedParticipantsList(
                        contactsSelectionController: controller,
                      ),
                    ),
                    _sliverRecentContacts(),
                    _sliverContactsList(),
                  ],
                  if (PlatformInfos.isMobile) _sliverPhonebookList(),
                ],
              ),
            ),
          ),
          if (!controller.isFullScreen) _webActionButton(context),
        ],
      ),
      bottomNavigationBar: controller.isFullScreen
          ? ValueListenableBuilder<bool>(
              valueListenable: controller
                  .selectedContactsMapNotifier
                  .haveSelectedContactsNotifier,
              builder: (context, haveSelectedContacts, _) => SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: LinagoraButton(
                  label: L10n.of(context)!.next,
                  width: double.infinity,
                  onPressed:
                      haveSelectedContacts || !controller.isSelectionRequired
                      ? () => controller.trySubmit(context)
                      : null,
                ),
              ),
            )
          : null,
    );

    return ScaffoldMessenger(child: child);
  }

  bool _isBanned(String matrixId) =>
      bannedHighlight && !room.canSelectToInvite(matrixId);

  void _onPersonTap(BuildContext context, PresentationContact contact) {
    if (_isBanned(contact.matrixId!)) {
      TwakeSnackBar.show(context, L10n.of(context)!.cannotInviteBannedMember);
      return;
    }
    _toggle(context, contact);
  }

  void _toggle(BuildContext context, PresentationContact contact) {
    final selection = controller.selectedContactsMapNotifier;
    final existing = selection.contactsList
        .where((c) => c.matrixId == contact.matrixId)
        .firstOrNull;
    selection.onContactTileTap(context, existing ?? contact);
  }

  Widget _sliverRecentContacts() {
    return ValueListenableBuilder(
      valueListenable: controller.presentationContactNotifier,
      builder: (context, state, child) {
        return state.fold((failure) => child!, (success) {
          if (success is ContactsLoading) {
            return const SliverToBoxAdapter(child: SizedBox());
          }
          return child!;
        });
      },
      child: ValueListenableBuilder(
        valueListenable: controller.presentationRecentContactNotifier,
        builder: (context, recentContacts, child) {
          if (recentContacts.isEmpty) {
            return child!;
          }
          return SliverExpandableList(
            title: L10n.of(context)!.recent,
            itemCount: recentContacts.length,
            itemBuilder: (context, index) {
              final disabled = controller.disabledContactIds.contains(
                recentContacts[index].directChatMatrixID,
              );
              return ContactItem(
                disableBannedUser: bannedHighlight,
                room: room,
                contact: recentContacts[index].toPresentationContact(),
                selectedContactsMapNotifier:
                    controller.selectedContactsMapNotifier,
                onSelectedContact: controller.onSelectedContact,
                highlightKeyword: controller.textEditingController.text,
                disabled: disabled,
              );
            },
          );
        },
        child: const SliverToBoxAdapter(child: SizedBox()),
      ),
    );
  }

  Widget _sliverContactsList() {
    final recentContact =
        controller.presentationRecentContactNotifier.value.isEmpty;

    return ValueListenableBuilder(
      valueListenable: controller.presentationContactNotifier,
      builder: (context, state, child) {
        return state.fold(
          (failure) {
            if (PlatformInfos.isMobile) {
              return child!;
            }
            final presentationRecentContact =
                controller.presentationRecentContactNotifier.value;
            if (presentationRecentContact.isNotEmpty) {
              return child!;
            }
            if (PlatformInfos.isDesktop) {
              if (failure is GetPresentationContactsFailure ||
                  failure is GetPresentationContactsEmpty) {
                final keyword = controller.textEditingController.text;
                if (keyword.isEmpty) {
                  return const SliverToBoxAdapter(child: EmptyContactBody());
                } else {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: ContactsSelectionListStyle.notFoundPadding,
                      child: NoContactsFound(
                        keyword: controller.textEditingController.text.isEmpty
                            ? null
                            : controller.textEditingController.text,
                      ),
                    ),
                  );
                }
              }
              return child!;
            } else {
              return controller.presentationPhonebookContactNotifier.value.fold(
                (_) {
                  if (controller.presentationPhonebookContactNotifier.value
                      .isRight()) {
                    return child!;
                  }
                  if (failure is GetPresentationContactsFailure ||
                      failure is GetPresentationContactsEmpty) {
                    final keyword = controller.textEditingController.text;
                    if (keyword.isEmpty) {
                      return const SliverToBoxAdapter(
                        child: EmptyContactBody(),
                      );
                    } else {
                      return SliverToBoxAdapter(
                        child: Padding(
                          padding: ContactsSelectionListStyle.notFoundPadding,
                          child: NoContactsFound(
                            keyword: controller.textEditingController.text,
                          ),
                        ),
                      );
                    }
                  }
                  return child!;
                },
                (success) => child!,
              );
            }
          },
          (success) {
            if (success is ContactsLoading) {
              return const SliverToBoxAdapter(child: LoadingContactWidget());
            }

            if (success is PresentationExternalContactSuccess &&
                recentContact) {
              if (controller
                  .presentationRecentContactNotifier
                  .value
                  .isNotEmpty) {
                return child!;
              }
              if (!PlatformInfos.isDesktop) {
                if (controller.phoneBookFilterSuccess) {
                  return child!;
                }
              }
              return SliverToBoxAdapter(
                child: ContactItem(
                  disableBannedUser: bannedHighlight,
                  room: room,
                  contact: success.contact,
                  selectedContactsMapNotifier:
                      controller.selectedContactsMapNotifier,
                  onSelectedContact: controller.onSelectedContact,
                  highlightKeyword: controller.textEditingController.text,
                  disabled: false,
                ),
              );
            }

            if (success is PresentationContactsSuccess) {
              final contacts = success.contacts;
              if (contacts.isEmpty &&
                  controller.textEditingController.text.isNotEmpty) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: ContactsSelectionListStyle.notFoundPadding,
                    child: NoContactsFound(
                      keyword: controller.textEditingController.text,
                    ),
                  ),
                );
              }
              return SliverExpandableList(
                title: L10n.of(context)!.linagoraContactsCount(contacts.length),
                itemCount: contacts.length,
                itemBuilder: (context, index) {
                  final disabled = controller.disabledContactIds.contains(
                    contacts[index].matrixId,
                  );
                  return ContactItem(
                    disableBannedUser: bannedHighlight,
                    room: room,
                    contact: contacts[index],
                    selectedContactsMapNotifier:
                        controller.selectedContactsMapNotifier,
                    onSelectedContact: controller.onSelectedContact,
                    highlightKeyword: controller.textEditingController.text,
                    disabled: disabled,
                    paddingTop: index == 0
                        ? ContactsSelectionListStyle.listPaddingTop
                        : 0,
                  );
                },
              );
            }

            return child!;
          },
        );
      },
      child: const SliverToBoxAdapter(child: SizedBox()),
    );
  }

  Widget _sliverPhonebookList() {
    return ValueListenableBuilder(
      valueListenable: controller.presentationPhonebookContactNotifier,
      builder: (context, phonebookContactState, child) {
        return phonebookContactState.fold(
          (failure) {
            if (!PlatformInfos.isMobile || controller.isFullScreen) {
              return child!;
            }
            final presentationRecentContact =
                controller.presentationRecentContactNotifier.value;
            if (failure is GetPresentationContactsFailure) {
              if (presentationRecentContact.isEmpty) {
                return controller.presentationContactNotifier.value.fold((
                  failure,
                ) {
                  if (failure is GetPresentationContactsFailure ||
                      failure is GetPresentationContactsEmpty) {
                    return SliverToBoxAdapter(
                      child: Padding(
                        padding: ContactsSelectionListStyle.notFoundPadding,
                        child: NoContactsFound(
                          keyword: controller.textEditingController.text.isEmpty
                              ? null
                              : controller.textEditingController.text,
                        ),
                      ),
                    );
                  }
                  return child!;
                }, (_) => child!);
              }
            }
            if (failure is GetPresentationContactsEmpty) {
              if (presentationRecentContact.isEmpty) {
                return controller.presentationContactNotifier.value.fold((
                  failure,
                ) {
                  if (failure is GetPresentationContactsFailure ||
                      failure is GetPresentationContactsEmpty) {
                    if (controller.textEditingController.text.isEmpty) {
                      return const SliverToBoxAdapter(
                        child: EmptyContactBody(),
                      );
                    } else {
                      return SliverToBoxAdapter(
                        child: Padding(
                          padding: ContactsSelectionListStyle.notFoundPadding,
                          child: NoContactsFound(
                            keyword: controller.textEditingController.text,
                          ),
                        ),
                      );
                    }
                  }
                  return child!;
                }, (_) => child!);
              }
            }
            return child!;
          },
          (success) {
            if (success is PresentationContactsSuccess) {
              final contacts = success.contacts;
              if (controller.isFullScreen) {
                return _phonebookPeople(context, contacts);
              }
              return SliverExpandableList(
                title: L10n.of(context)!.linagoraContactsCount(contacts.length),
                itemCount: contacts.length,
                itemBuilder: (context, index) {
                  if (contacts[index].matrixId != null &&
                      contacts[index].matrixId!.isNotEmpty) {
                    final disabled = controller.disabledContactIds.contains(
                      contacts[index].matrixId,
                    );
                    return ContactItem(
                      disableBannedUser: bannedHighlight,
                      room: room,
                      contact: contacts[index],
                      selectedContactsMapNotifier:
                          controller.selectedContactsMapNotifier,
                      onSelectedContact: controller.onSelectedContact,
                      highlightKeyword: controller.textEditingController.text,
                      disabled: disabled,
                      paddingTop: index == 0
                          ? ContactsSelectionListStyle.listPaddingTop
                          : 0,
                    );
                  }
                  return const SizedBox();
                },
              );
            }
            return child!;
          },
        );
      },
      child: const SliverToBoxAdapter(child: SizedBox()),
    );
  }

  Widget _phonebookPeople(
    BuildContext context,
    List<PresentationContact> contacts,
  ) {
    final people = contacts
        .where((contact) => contact.matrixId?.isNotEmpty == true)
        .toList();
    if (people.isEmpty) return const SliverToBoxAdapter();
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: PeopleSectionHeader(L10n.of(context)!.contacts),
        ),
        _phonebookRows(people),
      ],
    );
  }

  Widget _phonebookRows(List<PresentationContact> people) {
    return ListenableBuilder(
      listenable: controller.selectedContactsMapNotifier,
      builder: (context, _) => SliverList.builder(
        itemCount: people.length,
        itemBuilder: (context, index) {
          final contact = people[index];
          final matrixId = contact.matrixId!;
          final banned = _isBanned(matrixId);
          final row = PersonPickerRow(
            person: Person(
              matrixId: matrixId,
              displayName: contact.displayName,
            ),
            selected: controller.selectedContactsMapNotifier.contactsList.any(
              (c) => c.matrixId == matrixId,
            ),
            enabled: !controller.disabledContactIds.contains(matrixId),
            onTap: () {
              if (_isBanned(matrixId)) {
                TwakeSnackBar.show(
                  context,
                  L10n.of(context)!.cannotInviteBannedMember,
                );
                return;
              }
              _toggle(context, contact);
            },
          );
          if (!banned) return row;
          return Opacity(
            opacity: LinagoraStateLayer.disabledContentOpacity,
            child: row,
          );
        },
      ),
    );
  }

  Widget _webActionButton(BuildContext context) {
    return Padding(
      padding: ContactsSelectionViewStyle.webActionsButtonPadding,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TwakeTextButton(
            onTap: () => Navigator.of(context).pop(),
            message: L10n.of(context)!.cancel,
            borderHover: ContactsSelectionViewStyle.webActionsButtonBorder,
            margin: ContactsSelectionViewStyle.webActionsButtonMargin,
            buttonDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(
                ContactsSelectionViewStyle.webActionsButtonBorder,
              ),
            ),
            styleMessage: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: LinagoraSysColors.material().primary,
            ),
          ),
          const SizedBox(width: 8.0),
          ValueListenableBuilder<bool>(
            valueListenable: controller
                .selectedContactsMapNotifier
                .haveSelectedContactsNotifier,
            builder: (context, haveSelectedContacts, _) {
              final canSubmit =
                  haveSelectedContacts || !controller.isSelectionRequired;
              return TwakeTextButton(
                onTap: () => canSubmit ? controller.trySubmit(context) : null,
                message: L10n.of(context)!.add,
                margin: ContactsSelectionViewStyle.webActionsButtonMargin,
                borderHover: ContactsSelectionViewStyle.webActionsButtonBorder,
                buttonDecoration: BoxDecoration(
                  color: canSubmit
                      ? LinagoraSysColors.material().primary
                      : LinagoraStateLayer(
                          LinagoraSysColors.material().onSurface,
                        ).opacityLayer2,
                  borderRadius: BorderRadius.circular(
                    ContactsSelectionViewStyle.webActionsButtonBorder,
                  ),
                ),
                styleMessage: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: canSubmit
                      ? LinagoraSysColors.material().onPrimary
                      : LinagoraSysColors.material().inverseSurface.withOpacity(
                          0.6,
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
