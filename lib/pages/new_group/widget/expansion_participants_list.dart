import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/widgets/contacts/person_list_item.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ExpansionParticipantsList extends StatefulWidget {
  final Set<PresentationContact> contactsList;

  const ExpansionParticipantsList({super.key, required this.contactsList});

  @override
  State<StatefulWidget> createState() => _ExpansionParticipantsListState();
}

class _ExpansionParticipantsListState extends State<ExpansionParticipantsList> {
  bool isExpanded = true;

  @override
  Widget build(BuildContext context) {
    final contacts = widget.contactsList.toList();
    return ListView.builder(
      key: const ValueKey("participants list"),
      padding: EdgeInsets.zero,
      physics: const BouncingScrollPhysics(),
      itemCount: isExpanded ? contacts.length + 1 : 1,
      itemBuilder: (context, index) => index == 0
          ? _buildHeader(context)
          : PersonListItem(
              matrixId: contacts[index - 1].matrixId ?? '',
              fallbackName: contacts[index - 1].displayName,
              subtitle: contacts[index - 1].matrixId,
            ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16.0),
      onTap: () => toggleExpansionList(),
      child: Padding(
        padding: const EdgeInsets.only(left: 8.0, right: 2.0),
        child: Row(
          children: [
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  Text(
                    L10n.of(
                      context,
                    )!.participantsCount(widget.contactsList.length),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: LinagoraRefColors.material().neutral[40],
                    ),
                  ),
                ],
              ),
            ),
            const Expanded(child: SizedBox.shrink()),
            TwakeIconButton(
              paddingAll: 6,
              buttonDecoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withOpacity(0.12),
              ),
              icon: isExpanded ? Icons.expand_less : Icons.expand_more,
              tooltip: isExpanded
                  ? L10n.of(context)!.shrink
                  : L10n.of(context)!.expand,
            ),
          ],
        ),
      ),
    );
  }

  void toggleExpansionList() {
    setState(() {
      isExpanded = !isExpanded;
    });
  }
}
