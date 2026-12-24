import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/new_private_chat/widget/no_contacts_found.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/widgets/contacts/people_search_providers.dart';
import 'package:twake_chat/widgets/contacts/person_list_item.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

/// Recent chats when the search is empty; otherwise the people the user
/// already shares a room with, the address book and the server directory.
class PeopleSearchSliver extends ConsumerStatefulWidget {
  const PeopleSearchSliver({
    super.key,
    required this.textEditingController,
    required this.onTap,
    this.addressBook = const [],
    this.isSelected,
    this.isDisabled,
    this.isBanned,
  });

  final TextEditingController textEditingController;
  final void Function(PresentationContact contact) onTap;
  final List<PresentationContact> addressBook;

  /// Null for a list that opens a chat; set, rows carry a check mark.
  final bool Function(String matrixId)? isSelected;
  final bool Function(String matrixId)? isDisabled;

  final bool Function(String matrixId)? isBanned;

  @override
  ConsumerState<PeopleSearchSliver> createState() => _PeopleSearchSliverState();
}

class _PeopleSearchSliverState extends ConsumerState<PeopleSearchSliver> {
  @override
  void initState() {
    super.initState();
    widget.textEditingController.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.textEditingController.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Map<String, Person> _knownPeople(String? ownId) {
    final people = {
      for (final person in ref.watch(knownPeopleProvider).value ?? <Person>[])
        person.matrixId: person,
    };
    for (final contact in widget.addressBook) {
      final matrixId = contact.matrixId;
      if (matrixId == null || matrixId.isEmpty) continue;
      people.putIfAbsent(
        matrixId,
        () => Person(matrixId: matrixId, displayName: contact.displayName),
      );
    }
    return people..remove(ownId);
  }

  bool _matches(Person person, String keyword) {
    final lower = keyword.toLowerCase();
    return person.matrixId.toLowerCase().contains(lower) ||
        (person.displayName?.toLowerCase().contains(lower) ?? false);
  }

  Widget _header(String text) =>
      SliverToBoxAdapter(child: PeopleSectionHeader(text));

  Widget _list(List<Person> people) {
    return SliverList.builder(
      itemCount: people.length,
      itemBuilder: (context, index) {
        final person = people[index];
        final row = PersonPickerRow(
          key: ValueKey(person.matrixId),
          person: person,
          selected: widget.isSelected?.call(person.matrixId),
          enabled: !(widget.isDisabled?.call(person.matrixId) ?? false),
          onTap: () => widget.onTap(
            PresentationContact(
              matrixId: person.matrixId,
              displayName: person.displayName ?? person.matrixId,
            ),
          ),
        );
        if (!(widget.isBanned?.call(person.matrixId) ?? false)) return row;
        return Opacity(
          opacity: LinagoraStateLayer.disabledContentOpacity,
          child: row,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final ownId = ref.watch(activeUserIdProvider);
    final keyword = widget.textEditingController.text.trim();
    if (keyword.isEmpty) {
      final recents = (ref.watch(recentPeopleProvider).value ?? const [])
          .where((p) => p.matrixId != ownId)
          .toList();
      if (recents.isEmpty) return const SliverToBoxAdapter();
      return SliverMainAxisGroup(
        slivers: [_header(l10n.recent), _list(recents)],
      );
    }

    final known = _knownPeople(ownId);
    final matches = known.values.where((p) => _matches(p, keyword)).toList()
      ..sort(
        (a, b) => (a.displayName ?? a.matrixId).compareTo(
          b.displayName ?? b.matrixId,
        ),
      );
    final isMatrixId = keyword.isMatrixUserId;
    final typed = isMatrixId && keyword != ownId && !known.containsKey(keyword)
        ? [Person(matrixId: keyword)]
        : const <Person>[];
    final directory = keyword.length < 2 || isMatrixId
        ? null
        : ref.watch(directoryPeopleProvider(keyword));
    final server = (directory?.value ?? const <Person>[])
        .where((p) => p.matrixId != ownId && !known.containsKey(p.matrixId))
        .toList();
    final pending = directory != null && directory is! AsyncData;

    if (typed.isEmpty && matches.isEmpty && server.isEmpty && !pending) {
      return SliverToBoxAdapter(child: NoContactsFound(keyword: keyword));
    }
    return SliverMainAxisGroup(
      slivers: [
        _list([...typed, ...matches]),
        if (server.isNotEmpty || pending) _header(l10n.onThisServer),
        if (server.isNotEmpty) _list(server),
        if (directory is AsyncLoading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: TwakeProgressIndicator(
                  size: TwakeProgressIndicatorSize.small,
                ),
              ),
            ),
          ),
        if (directory is AsyncError)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                l10n.couldNotSearchServer,
                style: LinagoraTextStyle.material().bodyMedium2.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class PeopleSectionHeader extends StatelessWidget {
  const PeopleSectionHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
      child: Text(
        text,
        style: LinagoraTextStyle.material().bodyMedium2.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class PersonPickerRow extends ConsumerWidget {
  const PersonPickerRow({
    super.key,
    required this.person,
    required this.onTap,
    this.selected,
    this.enabled = true,
  });

  final Person person;
  final VoidCallback onTap;
  final bool? selected;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasChat =
        ref.watch(hasDirectChatProvider(person.matrixId)).value ?? false;
    return PersonListItem(
      matrixId: person.matrixId,
      fallbackName: person.displayName,
      subtitle: hasChat ? L10n.of(context)!.existingChat : person.matrixId,
      selected: selected,
      enabled: enabled,
      onTap: onTap,
    );
  }
}
