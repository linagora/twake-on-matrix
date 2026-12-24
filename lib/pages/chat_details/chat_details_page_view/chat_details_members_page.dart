import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_member_picker/selected_user_notifier.dart';
import 'package:twake_chat/pages/chat_details/participant_list_item/participant_list_item.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

class ChatDetailsMembersPage extends StatelessWidget {
  final ValueNotifier<List<User>?> displayMembersNotifier;
  final int actualMembersCount;
  final VoidCallback openDialogInvite;
  final VoidCallback requestMoreMembersAction;
  final VoidCallback? onUpdatedMembers;
  final SelectedUsersMapChangeNotifier selectedUsersMapChangeNotifier;
  final bool isMobileAndTablet;
  final void Function(User member)? onSelectMember;
  final void Function(User member)? onRemoveMember;
  final void Function(User member, {DefaultPowerLevelMember? role})?
  onChangeRole;
  final VoidCallback? onAddMembers;

  const ChatDetailsMembersPage({
    super.key,
    required this.displayMembersNotifier,
    required this.actualMembersCount,
    required this.openDialogInvite,
    required this.requestMoreMembersAction,
    required this.isMobileAndTablet,
    required this.selectedUsersMapChangeNotifier,
    this.onUpdatedMembers,
    this.onSelectMember,
    this.onRemoveMember,
    this.onChangeRole,
    this.onAddMembers,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ValueListenableBuilder(
      valueListenable: displayMembersNotifier,
      builder: (context, members, child) {
        final memberList = members ?? <User>[];
        final canRequestMoreMembers = memberList.length < actualMembersCount;
        // A single scroll view (instead of a Column with a fixed header and an
        // Expanded list) so the page never overflows when the enclosing
        // NestedScrollView gives it a short height, e.g. while its header is
        // expanded or mid-scroll. The "Add members" row is kept pinned so it
        // stays visible above the scrollable list, exactly like before.
        return CustomScrollView(
          slivers: [
            if (onAddMembers != null)
              SliverPersistentHeader(
                pinned: true,
                delegate: _AddMembersHeaderDelegate(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerLowest,
                  child: InkWell(
                    onTap: onAddMembers,
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Icon(
                              Icons.person_add_outlined,
                              color: Theme.of(context).colorScheme.primary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              L10n.of(context)!.addMembers,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelLarge?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              sliver: SliverList.builder(
                itemCount: memberList.length + (canRequestMoreMembers ? 1 : 0),
                itemBuilder: (BuildContext context, int index) {
                  if (index < memberList.length) {
                    return ListenableBuilder(
                      listenable: selectedUsersMapChangeNotifier,
                      builder: (context, child) {
                        final member = memberList[index];
                        return ParticipantListItem(
                          key: ValueKey(member.id),
                          member,
                          onUpdatedMembers: onUpdatedMembers,
                          selectionMode: selectedUsersMapChangeNotifier
                              .getSelectionModeForUser(member),
                          onSelectMember: onSelectMember,
                          onRemoveMember: onRemoveMember,
                          onChangeRole: onChangeRole,
                        );
                      },
                    );
                  }
                  return ListTile(
                    title: Text(
                      L10n.of(context)!.loadCountMoreParticipants(
                        (actualMembersCount - memberList.length).toString(),
                      ),
                    ),
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(
                        context,
                      ).scaffoldBackgroundColor,
                      child: Icon(
                        Icons.refresh,
                        color: TwakeUiColors.of(context).text.disabled,
                      ),
                    ),
                    onTap: requestMoreMembersAction,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AddMembersHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _AddMembersHeaderDelegate({
    required this.backgroundColor,
    required this.child,
  });

  final Color backgroundColor;
  final Widget child;

  static const double _headerHeight = 64;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Material(color: backgroundColor, child: child);
  }

  @override
  double get maxExtent => _headerHeight;

  @override
  double get minExtent => _headerHeight;

  @override
  bool shouldRebuild(covariant _AddMembersHeaderDelegate oldDelegate) =>
      oldDelegate.child != child ||
      oldDelegate.backgroundColor != backgroundColor;
}
