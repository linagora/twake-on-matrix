import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/providers/personal_contact_providers.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/edit_contact/edit_contact_sheet.dart';

class EditContactAction extends ConsumerWidget {
  const EditContactAction({super.key, required this.matrixId});

  final String matrixId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contact = ref.watch(personalContactProvider(matrixId)).value;
    if (contact == null) return const SizedBox.shrink();
    return TextButton(
      onPressed: () => showEditContactSheet(context, contact),
      child: Text(L10n.of(context)!.edit),
    );
  }
}
