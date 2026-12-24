import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/pages/search/recent_item_widget_style.dart';
import 'package:twake_chat/presentation/extensions/room_summary_extension.dart';
import 'package:twake_chat/presentation/model/search/presentation_search.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/highlight_text.dart';
import 'package:twake_chat/widgets/twake_components/twake_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

class RecentItemWidget extends StatelessWidget {
  final PresentationSearch presentationSearch;
  final String highlightKeyword;
  final Client client;
  final void Function()? onTap;
  final double? avatarSize;

  const RecentItemWidget({
    required this.presentationSearch,
    required this.highlightKeyword,
    this.onTap,
    super.key,
    required this.client,
    this.avatarSize,
  });

  @override
  Widget build(BuildContext context) {
    return TwakeInkWell(
      onTap: onTap,
      child: SizedBox(
        height: RecentItemStyle.recentItemHeight,
        child: TwakeListItem(
          height: RecentItemStyle.recentItemHeight,
          child: Padding(
            padding: RecentItemStyle.paddingRecentItem,
            child: _buildInformationWidget(context),
          ),
        ),
      ),
    );
  }

  Widget _buildInformationWidget(BuildContext context) {
    if (presentationSearch is ContactPresentationSearch) {
      return _ContactInformation(
        contactPresentationSearch:
            presentationSearch as ContactPresentationSearch,
        searchKeyword: highlightKeyword,
        avatarSize: avatarSize,
      );
    } else {
      final recentChatPresentationSearch =
          presentationSearch as RecentChatPresentationSearch;
      if (recentChatPresentationSearch.directChatMatrixID == null) {
        return _GroupChatInformation(
          client: client,
          recentChatPresentationSearch: recentChatPresentationSearch,
          searchKeyword: highlightKeyword,
          avatarSize: avatarSize,
        );
      } else {
        return _DirectChatInformation(
          client: client,
          recentChatPresentationSearch: recentChatPresentationSearch,
          searchKeyword: highlightKeyword,
          avatarSize: avatarSize,
        );
      }
    }
  }
}

class _GroupChatInformation extends StatelessWidget {
  final RecentChatPresentationSearch recentChatPresentationSearch;
  final Client client;
  final String? searchKeyword;
  final double? avatarSize;

  const _GroupChatInformation({
    required this.recentChatPresentationSearch,
    this.searchKeyword,
    required this.client,
    this.avatarSize,
  });

  @override
  Widget build(BuildContext context) {
    final actualMembersCount =
        recentChatPresentationSearch.roomSummary?.actualMembersCount ?? 0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: RecentItemStyle.avatarSize,
          child: Avatar(
            name: recentChatPresentationSearch.displayName,
            mxContent: recentChatPresentationSearch.getAvatarUriByMatrixId(
              client: client,
            ),
            size: avatarSize ?? RecentItemStyle.avatarSize,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SearchHighlightText(
                text: recentChatPresentationSearch.displayName ?? "",
                style: TwakeThemes.listItemTitleStyle(context),
                searchWord: searchKeyword,
              ),
              Text(
                L10n.of(context)!.countMembers(actualMembersCount),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                softWrap: false,
                style: TwakeThemes.listItemSubtitleStyle(context),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SearchHighlightText extends StatelessWidget {
  final String text;
  final String? searchWord;
  final TextStyle? style;

  const _SearchHighlightText({required this.text, this.searchWord, this.style});

  @override
  Widget build(BuildContext context) {
    return HighlightText(
      text: text,
      style: style,
      searchWord: searchWord,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
    );
  }
}

class _DirectChatInformation extends StatelessWidget {
  final RecentChatPresentationSearch recentChatPresentationSearch;
  final Client client;
  final String? searchKeyword;
  final double? avatarSize;

  const _DirectChatInformation({
    required this.recentChatPresentationSearch,
    this.searchKeyword,
    required this.client,
    this.avatarSize,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Avatar(
          name: recentChatPresentationSearch.displayName,
          mxContent: recentChatPresentationSearch.getAvatarUriByMatrixId(
            client: client,
          ),
          size: avatarSize ?? RecentItemStyle.avatarSize,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SearchHighlightText(
                text: recentChatPresentationSearch.displayName ?? "",
                style: TwakeThemes.listItemTitleStyle(context),
                searchWord: searchKeyword,
              ),
              _SearchHighlightText(
                text: recentChatPresentationSearch.directChatMatrixID ?? "",
                style: TwakeThemes.listItemSubtitleStyle(context),
                searchWord: searchKeyword,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ContactInformation extends StatelessWidget {
  final ContactPresentationSearch contactPresentationSearch;
  final String? searchKeyword;
  final double? avatarSize;

  const _ContactInformation({
    required this.contactPresentationSearch,
    this.searchKeyword,
    this.avatarSize,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Consumer(
          builder: (context, ref, _) {
            final matrixId = contactPresentationSearch.matrixId;
            return Avatar(
              mxContent: matrixId == null
                  ? null
                  : ref.watch(contactAvatarProvider(matrixId)),
              name: contactPresentationSearch.displayName,
              size: avatarSize ?? RecentItemStyle.avatarSize,
            );
          },
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _SearchHighlightText(
                      text: contactPresentationSearch.displayName ?? "",
                      style: TwakeThemes.listItemTitleStyle(context),
                      searchWord: searchKeyword,
                    ),
                  ),
                  if (contactPresentationSearch.matrixId != null &&
                      contactPresentationSearch.matrixId!.isCurrentMatrixId(
                        context,
                      )) ...[
                    const SizedBox(width: 8.0),
                    TwakeChip(
                      text: L10n.of(context)!.owner,
                      textColor: Theme.of(context).colorScheme.primary,
                    ),
                  ],
                ],
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (contactPresentationSearch.matrixId != null)
                      _SearchHighlightText(
                        text: contactPresentationSearch.matrixId ?? "",
                        style: TwakeThemes.listItemSubtitleStyle(context),
                        searchWord: searchKeyword,
                      ),
                    if (searchKeyword?.isNotEmpty == true) ...[
                      if (searchKeyword?.isPhoneNumberFormatted() == true) ...[
                        Flexible(child: _displayPrimaryPhoneNumber(context)),
                      ] else ...[
                        Flexible(child: _displayPrimaryEmail(context)),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _displayPrimaryEmail(BuildContext context) {
    if (contactPresentationSearch.primaryEmail.isEmpty) {
      return const SizedBox();
    }
    return _SearchHighlightText(
      text: contactPresentationSearch.primaryEmail,
      style: TwakeThemes.listItemSubtitleStyle(context),
      searchWord: searchKeyword,
    );
  }

  Widget _displayPrimaryPhoneNumber(BuildContext context) {
    if (contactPresentationSearch.primaryPhoneNumber.isEmpty) {
      return const SizedBox();
    }
    return _SearchHighlightText(
      text: contactPresentationSearch.primaryPhoneNumber,
      style: TwakeThemes.listItemSubtitleStyle(context),
      searchWord: searchKeyword,
    );
  }
}
