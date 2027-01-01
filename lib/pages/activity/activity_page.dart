import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/repository/activity/activity_mentions_repository.provider.dart';
import 'package:twake_chat/data/repository/activity/activity_reactions_repository.provider.dart';
import 'package:twake_chat/domain/activity/usecases/mark_room_read_use_case.provider.dart';
import 'package:twake_chat/domain/activity/usecases/watch_activity_use_case.provider.dart';
import 'package:twake_chat/domain/activity/usecases/watch_unread_mention_count_use_case.provider.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/exceptions/saved_messages_exception.dart';
import 'package:twake_chat/domain/saved_messages/usecases/set_message_saved_usecase.provider.dart';
import 'package:twake_chat/domain/saved_messages/usecases/watch_saved_activity_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/activity/activity_day_groups.dart';
import 'package:twake_chat/pages/activity/activity_filter.dart';
import 'package:twake_chat/pages/activity/activity_open_item.dart';
import 'package:twake_chat/pages/activity/activity_row.dart';
import 'package:twake_chat/pages/activity/activity_search.dart';
import 'package:twake_chat/pages/activity/activity_view_controller.dart';
import 'package:twake_chat/pages/chat_list/chat_list_header_style.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_appbar_style.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/app_bars/header_search_bar_slot.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_action.dart';
import 'package:twake_chat/widgets/context_menu_builder_ios_paste_without_permission.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills.dart';
import 'package:twake_chat/widgets/twake_components/twake_search_bar.dart';

/// THR-M-12: the tab that gathers what happened in the rooms of the user.
class ActivityPage extends ConsumerStatefulWidget {
  const ActivityPage({
    super.key,
    this.bottomNavigationBar,
    this.onOpenSettings,
  });

  final Widget? bottomNavigationBar;
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends ConsumerState<ActivityPage> {
  // Listened to rather than onChanged: a paste injected by the iOS menu sets the text without it.
  late final TextEditingController _search = TextEditingController(
    text: ref.read(activityViewControllerProvider).query,
  )..addListener(_syncQuery);

  void _syncQuery() {
    if (ref.read(activityViewControllerProvider).query == _search.text) return;
    ref.read(activityViewControllerProvider.notifier).search(_search.text);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _actOn(ActivityItem item) => switch (item) {
    ActivityItem(kind: ActivityKind.saved, :final eventId?) => _unsave(
      item.roomId,
      eventId,
    ),
    ActivityItem(kind: ActivityKind.unreadRoom) => _markRead(item.roomId),
    _ => Future.value(),
  };

  Future<void> _unsave(String roomId, String eventId) async {
    final setMessageSaved = ref.read(setMessageSavedUseCaseProvider);
    try {
      await setMessageSaved.execute(
        roomId: roomId,
        eventId: eventId,
        isSaved: false,
      );
    } on SavedMessagesException {
      if (!mounted) return;
      TwakeSnackBar.show(context, L10n.of(context)!.oopsSomethingWentWrong);
    }
  }

  Future<void> _markRead(String roomId) =>
      _markReadWith(ref.read(markRoomReadUseCaseProvider).execute, roomId);

  Future<void> _markReadWith(
    Future<void> Function(String roomId) markRead,
    String roomId,
  ) async {
    try {
      await markRead(roomId);
    } on Exception {
      // Logged by the use case. The room stays in the list: the button can be pressed again.
    }
  }

  /// At most 3 receipts at a time: a long list must not hit the rate limit.
  Future<void> _markAllRead(List<String> roomIds) {
    // Read once, before the workers: leaving the page mid-run must not touch ref.
    final markRead = ref.read(markRoomReadUseCaseProvider).execute;
    final pending = roomIds.iterator;
    Future<void> markNext() async {
      while (pending.moveNext()) {
        await _markReadWith(markRead, pending.current);
      }
    }

    return Future.wait(
      List.generate(min(3, roomIds.length), (_) => markNext()),
    );
  }

  /// The mentions come from the server: a progress while they load, a way to
  /// ask again when they cannot be read.
  Widget _mentionsList(
    BuildContext context,
    AsyncValue<List<ActivityItem>> mentions,
    Iterable<ActivityItem> shown,
    ActivityFilter filter,
  ) => switch (mentions) {
    AsyncLoading() => const Center(child: CircularProgressIndicator()),
    AsyncError() => Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(L10n.of(context)!.activityMentionsLoadFailed),
          TextButton(
            onPressed: () => ref.invalidate(activityMentionsProvider),
            child: Text(L10n.of(context)!.activityTryAgain),
          ),
        ],
      ),
    ),
    _ => _list(context, shown, filter),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final view = ref.watch(activityViewControllerProvider);
    // The search is reset with the account, not by typing.
    ref.listen(activityViewControllerProvider, (_, next) {
      if (next.query != _search.text) _search.text = next.query;
    });
    final count = ref.watch(unreadMentionCountProvider).value ?? 0;
    final rooms = ref.watch(activityItemsProvider).value ?? const [];
    final isMobile = ContactsAppbarStyle.responsiveUtils.isMobile(context);
    final mentions = ref.watch(activityMentionsProvider);
    final reactions = ref.watch(activityReactionsProvider).value ?? const [];
    final saved = view.filter == ActivityFilter.saved
        ? ref.watch(activitySavedProvider).value
        : null;
    final items = [...rooms, ...?mentions.value, ...reactions, ...?saved];
    final shown = searchActivity(
      items.where((item) => view.filter.includes(item.kind)),
      view.query,
    );
    final unreadRoomIds = [
      for (final item in rooms)
        if (item.kind == ActivityKind.unreadRoom) item.roomId,
    ];
    void markAllRead() => _markAllRead(unreadRoomIds);
    return Scaffold(
      extendBody: true,
      bottomNavigationBar: widget.bottomNavigationBar,
      appBar: TwakeAppBar(
        title: l10n.activity,
        context: context,
        onOpenSettings: widget.onOpenSettings,
        titleTrailing: count > 0 ? _CountBadge(count: count) : null,
        capsuleActions: [
          if (isMobile)
            TwakeAppBarAction(
              icon: Icons.done_all,
              tooltip: l10n.activityMarkAllRead,
              onPressed: unreadRoomIds.isEmpty ? null : markAllRead,
            ),
        ],
        actions: [
          if (!isMobile)
            TextButton(
              onPressed: unreadRoomIds.isEmpty ? null : markAllRead,
              child: Text(l10n.activityMarkAllRead),
            ),
        ],
      ),
      body: Column(
        children: [
          _searchRegion(
            isMobile: isMobile,
            child: TwakeSearchBar(
              controller: _search,
              hintText: l10n.search,
              clearTooltip: l10n.clear,
              contextMenuBuilder: mobileTwakeContextMenuBuilder,
            ),
          ),
          FilterPills(
            semanticsLabel: l10n.roomListFilters,
            pills: [
              for (final filter in ActivityFilter.values)
                FilterPill(
                  label: filter.label(l10n),
                  isSelected: filter == view.filter,
                  onTap: () => ref
                      .read(activityViewControllerProvider.notifier)
                      .selectFilter(filter),
                ),
            ],
          ),
          Expanded(child: _filtered(context, view.filter, shown)),
        ],
      ),
    );
  }

  Widget _searchRegion({required bool isMobile, required Widget child}) =>
      isMobile
      ? HeaderSearchBarSlot(child: child)
      : Container(
          height: ChatListHeaderStyle.searchBarContainerHeight,
          padding: ChatListHeaderStyle.searchInputPadding,
          alignment: Alignment.center,
          child: child,
        );

  Widget _filtered(
    BuildContext context,
    ActivityFilter filter,
    Iterable<ActivityItem> shown,
  ) => switch (filter) {
    ActivityFilter.mentions => _mentionsList(
      context,
      ref.watch(activityMentionsProvider),
      shown,
      filter,
    ),
    ActivityFilter.saved
        when ref.watch(activitySavedProvider) is AsyncLoading =>
      const Center(child: CircularProgressIndicator()),
    _ => _list(context, shown, filter),
  };

  Widget _list(
    BuildContext context,
    Iterable<ActivityItem> shown,
    ActivityFilter filter,
  ) {
    final entries = groupByDay(shown);
    if (entries.isEmpty) {
      return Center(
        child: Text(
          switch (filter) {
            ActivityFilter.replies => L10n.of(
              context,
            )!.activityNoThreadFollowed,
            ActivityFilter.saved => L10n.of(context)!.activityNothingSaved,
            ActivityFilter.all ||
            ActivityFilter.unread ||
            ActivityFilter.mentions => L10n.of(context)!.activityNothingToShow,
          },
          style: LinagoraTextStyle.material().bodyMedium.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView.builder(
      itemCount: entries.length,
      itemBuilder: (context, index) => switch (entries[index]) {
        ActivityDayHeader(:final day) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            dayLabel(context, day),
            style: LinagoraTextStyle.material().labelLarge.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        ActivityItemEntry(:final item) => ActivityRow(
          item: item,
          onTap: () => openActivityItem(context, item),
          onAction: () => _actOn(item),
        ),
      },
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.error,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: scheme.onError),
      ),
    );
  }
}
