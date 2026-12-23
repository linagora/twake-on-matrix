import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:linagora_design_flutter/style/linagora_text_style.dart';
import 'package:twake_chat/domain/contact/entities/personal_contact.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/providers/edit_contact_controller.dart';
import 'package:twake_chat/pages/contacts_tab/states/edit_contact_state.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/add_contact/widgets/add_contact_info.dart';

Future<void> showEditContactSheet(
  BuildContext context,
  PersonalContact contact,
) => showModalBottomSheet(
  context: context,
  backgroundColor: LinagoraSysColors.material().onPrimary,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
  ),
  useSafeArea: true,
  isScrollControlled: true,
  builder: (context) => EditContactSheet(contact: contact),
);

class EditContactSheet extends ConsumerStatefulWidget {
  const EditContactSheet({super.key, required this.contact});

  final PersonalContact contact;

  @override
  ConsumerState<EditContactSheet> createState() => _EditContactSheetState();
}

class _EditContactSheetState extends ConsumerState<EditContactSheet> {
  late String _name = widget.contact.displayName;

  Future<void> _save() async {
    if (_name.trim().isEmpty) return;
    final saved = await ref
        .read(editContactControllerProvider(widget.contact.matrixId).notifier)
        .save(widget.contact, _name);
    if (saved && mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(
      editContactControllerProvider(widget.contact.matrixId),
    );
    final isSaving = state is EditContactSaving;
    final isNameEmpty = _name.trim().isEmpty;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 14),
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.cancel),
              ),
              Expanded(
                child: Text(
                  l10n.editContact,
                  style: LinagoraTextStyle.material().bodyLarge1,
                  textAlign: TextAlign.center,
                ),
              ),
              TextButton(
                onPressed: isSaving || isNameEmpty ? null : _save,
                child: isSaving
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.save),
              ),
            ],
          ),
          AddContactInfo(
            title: l10n.contactName,
            initialValue: widget.contact.displayName,
            onChanged: (value) => setState(() => _name = value),
            iconData: Icons.person_outline,
            additionalHorizontalPadding: 20,
            autoFocus: true,
            maxLength: PersonalContact.maxNameLength,
            errorMessage: isNameEmpty ? l10n.contactNameRequired : null,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
          ),
          AddContactInfo(
            title: l10n.matrixId,
            initialValue: widget.contact.matrixId,
            onChanged: (_) {},
            assetPath: Assets.images.icMatrixid.path,
            additionalHorizontalPadding: 20,
            readOnly: true,
          ),
          if (state is EditContactFailed)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                l10n.contactNameSaveFailed,
                style: textTheme.bodyMedium?.copyWith(
                  color: LinagoraSysColors.material().error,
                ),
              ),
            ),
          SizedBox(height: 30 + MediaQuery.viewInsetsOf(context).bottom),
        ],
      ),
    );
  }
}
