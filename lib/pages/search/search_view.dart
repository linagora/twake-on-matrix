import 'package:twake_chat/domain/app_state/search/pre_search_state.dart';
import 'package:twake_chat/pages/search/public_groups_search_section.dart';
import 'package:twake_chat/pages/search/recent_contacts_banner_widget.dart';
import 'package:twake_chat/pages/search/recent_item_widget.dart';
import 'package:twake_chat/pages/search/search.dart';
import 'package:twake_chat/pages/search/search_external_contact.dart';
import 'package:linagora_design_flutter/search/linagora_search_bar.dart';
import 'package:twake_chat/widgets/context_menu_builder_ios_paste_without_permission.dart';
import 'package:twake_chat/pages/dialer/pip/dismiss_keyboard.dart';
import 'package:twake_chat/pages/search/search_view_style.dart';
import 'package:twake_chat/pages/search/server_search_view.dart';
import 'package:twake_chat/presentation/model/search/presentation_server_side_empty_search.dart';
import 'package:twake_chat/presentation/model/search/presentation_server_side_search.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Consumer;
import 'package:twake_chat/providers/matrix_client_provider.dart';

class SearchView extends StatelessWidget {
  final SearchScreenState searchController;

  /// Under the chat list header of a phone, driven by the field of the bottom
  /// bar: no app bar, no field, no back arrow.
  final bool embedded;

  const SearchView(this.searchController, {super.key, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final results = _results(context);
    if (embedded) return results;
    return Scaffold(
      backgroundColor: LinagoraSysColors.material().onPrimary,
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(SearchViewStyle.toolbarHeightSearch),
        child: _buildAppBarSearch(context),
      ),
      body: results,
    );
  }

  Widget _results(BuildContext context) {
    final l10n = L10n.of(context)!;
    return CustomScrollView(
      physics: const ClampingScrollPhysics(),
      controller: searchController.scrollController,
      slivers: [
        ValueListenableBuilder(
          valueListenable: searchController.preSearchRecentContactsNotifier,
          builder: (context, value, emptyChild) =>
              value.fold((failure) => emptyChild!, (success) {
                switch (success) {
                  case final PreSearchRecentContactsSuccess data:
                    return ValueListenableBuilder(
                      valueListenable: searchController.textEditingController,
                      builder: (context, textEditingValue, child) {
                        if (textEditingValue.text.isNotEmpty) {
                          return emptyChild!;
                        }
                        return SliverToBoxAdapter(
                          child: PreSearchRecentContactsContainer(
                            searchController: searchController,
                            recentRooms: data.rooms,
                          ),
                        );
                      },
                    );
                  default:
                    return emptyChild!;
                }
              }),
          child: const SliverToBoxAdapter(),
        ),
        _RecentChatAndContactsHeader(searchController: searchController),
        _recentChatsWidget(),
        PublicGroupsSearchSection(
          searchTerm: searchController.publicGroupsSearchTerm,
          header: _SearchHeader(
            header: l10n.publicGroupsYouCanJoin,
            searchController: searchController,
            needShowMore: false,
          ),
        ),
        ValueListenableBuilder(
          valueListenable:
              searchController.serverSearchController.searchResultsNotifier,
          builder: ((context, searchResults, child) {
            if (searchResults is PresentationServerSideEmptySearch) {
              return child!;
            }

            if (searchResults is PresentationServerSideSearch) {
              if (searchResults.searchResults.isEmpty) {
                return child!;
              }
              return _SearchHeader(
                header: l10n.messages,
                searchController: searchController,
                needShowMore: false,
              );
            }
            return child!;
          }),
          child: _EmptySliverBox(),
        ),
        ServerSearchMessagesList(searchController: searchController),
        ValueListenableBuilder(
          valueListenable:
              searchController.serverSearchController.isLoadingMoreNotifier,
          builder: (context, isLoadingMore, _) {
            return SliverToBoxAdapter(
              child: isLoadingMore
                  ? const CenterLoadingIndicator()
                  : const SizedBox(),
            );
          },
        ),
      ],
    );
  }

  Widget _recentChatsWidget() {
    return SliverToBoxAdapter(
      child: ValueListenableBuilder(
        valueListenable: searchController
            .searchContactAndRecentChatController!
            .isShowChatsAndContactsNotifier,
        builder: (context, isShowMore, _) {
          return ValueListenableBuilder(
            valueListenable: searchController
                .searchContactAndRecentChatController!
                .recentAndContactsNotifier,
            builder: (context, contacts, emptyChild) {
              if (contacts.isEmpty) {
                final keyword = searchController.textEditingController.text;
                if (searchController.isSearchMatrixUserId) {
                  return SearchExternalContactWidget(
                    keyword: keyword,
                    searchController: searchController,
                  );
                }
                return emptyChild!;
              }

              if (searchController.isShowMore) {
                return const SizedBox.shrink();
              }

              return Consumer(
                builder: (context, ref, _) {
                  final client = ref.watch(matrixClientProvider);
                  return ListView.builder(
                    padding: SearchViewStyle.paddingRecentChats,
                    shrinkWrap: true,
                    physics: const ClampingScrollPhysics(),
                    itemCount: contacts.length,
                    itemBuilder: (context, index) {
                      return RecentItemWidget(
                        highlightKeyword:
                            searchController.textEditingController.text,
                        presentationSearch: contacts[index],
                        client: client,
                        key: Key('chat_recent_${contacts[index].id}'),
                        onTap: () {
                          searchController.onSearchItemTap(contacts[index]);
                        },
                      );
                    },
                  );
                },
              );
            },
            child: const SizedBox(),
          );
        },
      ),
    );
  }

  Widget _buildAppBarSearch(BuildContext context) {
    final l10n = L10n.of(context)!;
    return AppBar(
      toolbarHeight: SearchViewStyle.toolbarHeightSearch,
      backgroundColor: LinagoraSysColors.material().onPrimary,
      leadingWidth: double.infinity,
      leading: Padding(
        padding: SearchViewStyle.paddingLeadingAppBar,
        child: Row(
          children: [
            TwakeIconButton(
              tooltip: l10n.back,
              icon: Icons.arrow_back_ios,
              onTap: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 4.0),
            Expanded(
              child: LinagoraSearchBar(
                controller: searchController.textEditingController,
                autofocus: true,
                hintText: l10n.search,
                clearTooltip: l10n.clear,
                onClear: searchController.onCloseSearchTapped,
                contextMenuBuilder: mobileTwakeContextMenuBuilder,
                onTapOutside: (_) => dismissKeyboard(context),
              ),
            ),
          ],
        ),
      ),
      bottom: PreferredSize(
        preferredSize: const Size(double.infinity, 6),
        child: Container(
          color: Theme.of(context).colorScheme.surfaceTint.withOpacity(0.08),
          height: 1,
        ),
      ),
    );
  }
}

class _RecentChatAndContactsHeader extends StatelessWidget {
  const _RecentChatAndContactsHeader({required this.searchController});

  final SearchScreenState searchController;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: searchController.textEditingController,
      builder: ((context, value, _) {
        final searchTerm = value.text;
        return ValueListenableBuilder(
          valueListenable: searchController
              .searchContactAndRecentChatController!
              .recentAndContactsNotifier,
          builder: (context, contacts, _) {
            if (searchTerm.isNotEmpty && contacts.isEmpty) {
              return _EmptySliverBox();
            }
            return _SearchHeader(
              searchController: searchController,
              header: searchTerm.isEmpty
                  ? L10n.of(context)!.recent
                  : L10n.of(context)!.chatsAndContacts,
              needShowMore: value.text.isNotEmpty,
            );
          },
        );
      }),
    );
  }
}

class _SearchHeader extends StatelessWidget {
  final String header;

  final SearchScreenState searchController;

  final bool needShowMore;

  const _SearchHeader({
    required this.header,
    required this.searchController,
    this.needShowMore = true,
  });

  @override
  Widget build(BuildContext context) {
    // No SliverAppBar: under the chat list header it would add the status
    // bar again, and the header is no app bar.
    return PinnedHeaderSliver(
      child: _chatsHeaders(context, header, needShowMore: needShowMore),
    );
  }

  Widget _chatsHeaders(
    BuildContext context,
    String headerText, {
    bool needShowMore = true,
  }) {
    return Container(
      width: double.infinity,
      height: SearchViewStyle.toolbarHeightOfSliverAppBar,
      padding: SearchViewStyle.paddingRecentChatsHeaders,
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              headerText,
              style: SearchViewStyle.headerTextStyle(context),
            ),
          ),
          if (needShowMore)
            InkWell(
              onTap: () {
                searchController.searchContactAndRecentChatController!
                    .toggleShowMore();
              },
              child: ValueListenableBuilder(
                valueListenable: searchController
                    .searchContactAndRecentChatController!
                    .isShowChatsAndContactsNotifier,
                builder: (context, isShowMore, _) {
                  return Text(
                    isShowMore
                        ? L10n.of(context)!.showMore
                        : L10n.of(context)!.showLess,
                    style: SearchViewStyle.headerTextStyle(context),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptySliverBox extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const SliverToBoxAdapter(child: SizedBox.shrink());
  }
}
