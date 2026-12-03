import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/new_private_chat/widget/no_contacts_found.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/widgets/contacts/people_search_providers.dart';
import 'package:twake_chat/widgets/contacts/person_list_item.dart';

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
  });

  final TextEditingController textEditingController;
  final void Function(PresentationContact contact) onTap;
  final List<PresentationContact> addressBook;

  /// Null for a list that opens a chat; set, rows carry a check mark.
  final bool Function(String matrixId)? isSelected;
  final bool Function(String matrixId)? isDisabled;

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

  Map<String, Person> _knownPeople() {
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
    return people;
  }

  bool _matches(Person person, String keyword) {
    final lower = keyword.toLowerCase();
    return person.matrixId.toLowerCase().contains(lower) ||
        (person.displayName?.toLowerCase().contains(lower) ?? false);
  }

  Widget _header(String text) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
        child: Text(
          text,
          style: LinagoraTextStyle.material().bodyMedium2.copyWith(
            color: LinagoraRefColors.material().tertiary[30],
          ),
        ),
      ),
    );
  }

  Widget _list(List<Person> people) {
    return SliverList.builder(
      itemCount: people.length,
      itemBuilder: (context, index) {
        final person = people[index];
        return _PersonRow(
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
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final keyword = widget.textEditingController.text.trim();
    if (keyword.isEmpty) {
      final recents = ref.watch(recentPeopleProvider).value ?? const [];
      if (recents.isEmpty) return const SliverToBoxAdapter();
      return SliverMainAxisGroup(
        slivers: [_header(l10n.recent), _list(recents)],
      );
    }

    final known = _knownPeople();
    final matches = known.values.where((p) => _matches(p, keyword)).toList()
      ..sort(
        (a, b) => (a.displayName ?? a.matrixId).compareTo(
          b.displayName ?? b.matrixId,
        ),
      );
    final isMatrixId = keyword.isMatrixUserId;
    final typed = isMatrixId && !known.containsKey(keyword)
        ? [Person(matrixId: keyword)]
        : const <Person>[];
    final server = keyword.length < 2 || isMatrixId
        ? const <Person>[]
        : (ref.watch(directoryPeopleProvider(keyword)).value ?? const [])
              .where((p) => !known.containsKey(p.matrixId))
              .toList();

    if (typed.isEmpty && matches.isEmpty && server.isEmpty) {
      return SliverToBoxAdapter(child: NoContactsFound(keyword: keyword));
    }
    return SliverMainAxisGroup(
      slivers: [
        _list([...typed, ...matches]),
        if (server.isNotEmpty) ...[_header(l10n.onThisServer), _list(server)],
      ],
    );
  }
}

class _PersonRow extends ConsumerWidget {
  const _PersonRow({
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
