import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/pages/new_group/selected_contacts_map_change_notifier.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/twake_components/twake_chip.dart';
import 'package:twake_chat/widgets/twake_components/twake_text_button.dart';

/// The people picked so far, as chips in one scrolling row, with their count.
class SelectedPeopleBar extends StatelessWidget {
  const SelectedPeopleBar({super.key, required this.selection});

  final SelectedContactsMapChangeNotifier selection;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return ListenableBuilder(
      listenable: selection,
      builder: (context, _) {
        final contacts = selection.contactsList.toList();
        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: contacts.isEmpty
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 48,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: contacts.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final contact = contacts[index];
                          final matrixId = contact.matrixId ?? '';
                          return Center(
                            child: Consumer(
                              builder: (context, ref, _) {
                                final isMatrixId = matrixId.isMatrixUserId;
                                final name =
                                    (isMatrixId
                                        ? ref
                                              .watch(
                                                contactDisplayProvider(
                                                  matrixId,
                                                ),
                                              )
                                              .value
                                              ?.resolvedDisplayName
                                        : null) ??
                                    contact.displayName ??
                                    matrixId;
                                return TwakeChip(
                                  text: name,
                                  textColor: Theme.of(
                                    context,
                                  ).colorScheme.onSurface,
                                  leading: Avatar(
                                    mxContent: isMatrixId
                                        ? ref.watch(
                                            contactAvatarProvider(matrixId),
                                          )
                                        : null,
                                    name: name,
                                    size: 24,
                                    fontSize: 10,
                                  ),
                                  onDeleted: () =>
                                      selection.unselectContact(contact),
                                  deleteTooltip: l10n.remove,
                                );
                              },
                            ),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.selectedCount(contacts.length),
                              style: LinagoraTextStyle.material().bodyMedium2
                                  .copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                          TwakeTextButton(
                            message: l10n.clearAllSelected,
                            constraints: const BoxConstraints(),
                            onTap: selection.unselectAllContacts,
                            styleMessage: LinagoraTextStyle.material()
                                .bodyMedium2
                                .copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
