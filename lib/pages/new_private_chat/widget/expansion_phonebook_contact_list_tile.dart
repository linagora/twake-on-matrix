import 'package:twake_chat/config/themes.dart';
import 'package:dartz/dartz.dart' as dartz;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/data/model/invitation/invitation_status_response.dart';
import 'package:twake_chat/domain/app_state/invitation/get_invitation_status_state.dart';
import 'package:twake_chat/domain/model/contact/contact_status.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_invitation.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/presentation/mixins/invitation_status_mixin.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/pages/new_private_chat/widget/contact_status_widget.dart';
import 'package:twake_chat/utils/adaptive_bottom_sheet.dart';
import 'package:twake_chat/utils/display_name_widget.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/avatar/avatar_style.dart';
import 'package:twake_chat/widgets/avatar/person_presence_badge.dart';
import 'package:twake_chat/widgets/highlight_text.dart';
import 'package:twake_chat/widgets/twake_components/twake_chip.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';

typedef OnExpansionListTileTap = void Function();

class ExpansionPhonebookContactListTile extends ConsumerStatefulWidget {
  final PresentationContact contact;
  final String highlightKeyword;
  final bool enableInvitation;
  final void Function()? onContactTap;

  const ExpansionPhonebookContactListTile({
    super.key,
    required this.contact,
    this.highlightKeyword = '',
    this.enableInvitation = false,
    this.onContactTap,
  });

  @override
  ConsumerState<ExpansionPhonebookContactListTile> createState() =>
      _ExpansionPhonebookContactListTileState();
}

class _ExpansionPhonebookContactListTileState
    extends ConsumerState<ExpansionPhonebookContactListTile>
    with InvitationStatusMixin {
  @override
  void initState() {
    if (widget.enableInvitation == true) {
      getInvitationStatus(
        userId: client.userID ?? '',
        contactId: widget.contact.id ?? '',
        contact: widget.contact,
      );
    }
    super.initState();
  }

  void _handleMatrixIdNull({
    required BuildContext context,
    required PresentationContact contact,
    InvitationStatusResponse? invitationStatus,
  }) async {
    Logs().d(
      'ExpansionPhonebookContactListTile::_handleMatrixIdNull '
      'hasMatrixId=${widget.contact.matrixId?.isNotEmpty == true} '
      'hasInvitation=${invitationStatus?.invitation != null}',
    );
    if (invitationStatus?.invitation != null &&
        invitationStatus!.invitation?.hasMatrixId == true) {
      widget.onContactTap?.call();
      return;
    }
    if (widget.contact.matrixId != null &&
        widget.contact.matrixId!.isNotEmpty) {
      widget.onContactTap?.call();
      return;
    }
    if (!widget.enableInvitation) return;
    if (client.userID == null || client.userID!.isEmpty) return;
    final result = await showAdaptiveBottomSheet<String?>(
      context: context,
      builder: (context) => ContactsInvitation(
        contact: contact,
        userId: client.userID!,
        invitationStatus: invitationStatus,
      ),
    );

    if (result != null) {
      getInvitationNetworkStatus(
        userId: client.userID ?? '',
        contactId: widget.contact.id ?? '',
        invitationId: result,
        contact: widget.contact,
      );
    }
  }

  @override
  void dispose() {
    disposeInvitationStatus();
    super.dispose();
  }

  Client get client => ref.read(matrixClientProvider);

  @override
  Widget build(BuildContext context) {
    return TwakeInkWell(
      onTap: _onContactTapHandler(
        context,
        widget.contact,
        getInvitationStatusNotifier.value
            .getSuccessOrNull<GetInvitationStatusSuccessState>()
            ?.invitationStatusResponse,
      ),
      child: TwakeListItem(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: 8.0,
            top: 8.0,
            bottom: 8.0,
          ),
          child: Consumer(
            key: widget.contact.matrixId?.isNotEmpty == true
                ? Key(widget.contact.matrixId!)
                : null,
            builder: (context, ref, _) {
              final matrixId = widget.contact.matrixId;
              final isOnTwake =
                  widget.contact.status == ContactStatus.active &&
                  matrixId?.isNotEmpty == true;
              final profile = isOnTwake
                  ? ref.watch(contactDisplayProvider(matrixId!)).value
                  : null;
              final avatar = profile == null
                  ? null
                  : ref.watch(contactAvatarProvider(matrixId!));
              final avatarImage = Avatar(
                mxContent: avatar,
                name: widget.contact.displayName,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: IgnorePointer(
                      child: !isOnTwake
                          ? avatarImage
                          : PersonPresenceBadge(
                              userId: matrixId!,
                              size: AvatarStyle.defaultSize,
                              child: avatarImage,
                            ),
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: SizedBox(
                      height: 64,
                      child: Row(
                        mainAxisSize: MainAxisSize.max,
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.max,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                IntrinsicWidth(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Row(
                                          children: [
                                            Flexible(
                                              child: BuildDisplayName(
                                                profileDisplayName:
                                                    widget.contact.displayName,
                                                contactDisplayName:
                                                    widget.contact.displayName,
                                                highlightKeyword:
                                                    widget.highlightKeyword,
                                                style:
                                                    TwakeThemes.listItemTitleStyle(
                                                      context,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (widget.contact.matrixId != null &&
                                          widget.contact.matrixId!
                                              .isCurrentMatrixId(context)) ...[
                                        const SizedBox(width: 8.0),
                                        TwakeChip(
                                          text: L10n.of(context)!.owner,
                                          textColor: Theme.of(
                                            context,
                                          ).colorScheme.primary,
                                        ),
                                      ],
                                      const SizedBox(width: 8.0),
                                      if (widget.contact.status != null &&
                                          widget.contact.status ==
                                              ContactStatus.inactive)
                                        ContactStatusWidget(
                                          status: widget.contact.status!,
                                        ),
                                    ],
                                  ),
                                ),
                                if (widget.contact.matrixId != null &&
                                    widget.contact.matrixId!.isNotEmpty) ...[
                                  HighlightText(
                                    text: widget.contact.matrixId!,
                                    searchWord: widget.highlightKeyword,
                                    style: TwakeThemes.listItemSubtitleStyle(
                                      context,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (widget.highlightKeyword.isNotEmpty) ...[
                                    if (widget.highlightKeyword
                                        .isPhoneNumberFormatted()) ...[
                                      _displayPhoneNumber(),
                                    ] else ...[
                                      _displayEmail(),
                                    ],
                                  ] else ...[
                                    _displayInformationDefault(),
                                  ],
                                ] else ...[
                                  _displayPhoneNumber(),
                                  _displayEmail(),
                                ],
                              ],
                            ),
                          ),
                          if (widget.contact.matrixId == null ||
                              widget.contact.matrixId!.isEmpty)
                            ValueListenableBuilder(
                              valueListenable: getInvitationStatusNotifier,
                              builder: _invitationIconBuilder,
                              child: _displayIconInvitation(),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _invitationIconBuilder(
    BuildContext context,
    dartz.Either<Failure, Success> status,
    Widget? child,
  ) {
    if (!widget.enableInvitation) {
      return const SizedBox();
    }

    return status.fold((failure) => child!, (success) {
      if (success is GetInvitationStatusLoadingState) {
        return const Padding(
          padding: EdgeInsets.all(8),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CupertinoActivityIndicator(),
          ),
        );
      }

      if (success is GetInvitationStatusSuccessState) {
        if (success.invitationStatusResponse.invitation?.hasMatrixId == true) {
          return const SizedBox();
        }
        return _displayIconInvitation(
          isExpired:
              success.invitationStatusResponse.invitation!.expiredTimeToInvite,
        );
      }

      return child!;
    });
  }

  Widget _displayIconInvitation({bool isExpired = true}) {
    return InkWell(
      onTap: () {
        _handleMatrixIdNull(
          context: context,
          contact: widget.contact,
          invitationStatus: getInvitationStatusNotifier.value
              .getSuccessOrNull<GetInvitationStatusSuccessState>()
              ?.invitationStatusResponse,
        );
      },
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      highlightColor: Colors.transparent,
      splashColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(
          Icons.person_add_alt_rounded,
          color: isExpired
              ? Theme.of(context).colorScheme.primary
              : const Color(0XFF00C853),
        ),
      ),
    );
  }

  Widget _displayInformationDefault() {
    if (widget.contact.primaryPhoneNumber.isNotEmpty) {
      return HighlightText(
        text: widget.contact.primaryPhoneNumber,
        searchWord: widget.highlightKeyword,
        style: TwakeThemes.listItemSubtitleStyle(context),
      );
    } else if (widget.contact.primaryEmail.isNotEmpty) {
      return HighlightText(
        text: widget.contact.primaryEmail,
        searchWord: widget.highlightKeyword,
        style: TwakeThemes.listItemSubtitleStyle(context),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    return const SizedBox();
  }

  Widget _displayPhoneNumber() {
    if (widget.contact.primaryPhoneNumber.isNotEmpty) {
      return HighlightText(
        text: widget.contact.primaryPhoneNumber,
        searchWord: widget.highlightKeyword,
        style: TwakeThemes.listItemSubtitleStyle(context),
      );
    }
    return const SizedBox();
  }

  Widget _displayEmail() {
    if (widget.contact.primaryEmail.isNotEmpty) {
      return HighlightText(
        text: widget.contact.primaryEmail,
        searchWord: widget.highlightKeyword,
        style: TwakeThemes.listItemSubtitleStyle(context),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    return const SizedBox();
  }

  dynamic Function()? _onContactTapHandler(
    BuildContext context,
    PresentationContact contact,
    InvitationStatusResponse? invitationStatus,
  ) {
    if (widget.enableInvitation) {
      return () => _handleMatrixIdNull(
        context: context,
        contact: contact,
        invitationStatus: invitationStatus,
      );
    }

    if (contact.matrixId == null || contact.matrixId!.isEmpty) {
      return null;
    }

    if (widget.onContactTap != null) {
      return () => widget.onContactTap!.call();
    }

    return null;
  }
}
