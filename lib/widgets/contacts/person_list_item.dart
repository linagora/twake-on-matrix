import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';

/// A person in a contacts list or picker: the profile name and avatar, read
/// from the store or the homeserver, so a typed Matrix ID shows its name too.
class PersonListItem extends ConsumerWidget {
  const PersonListItem({
    super.key,
    required this.matrixId,
    this.fallbackName,
    this.subtitle,
    this.onTap,
    this.selected,
    this.enabled = true,
  });

  final String matrixId;
  final String? fallbackName;
  final String? subtitle;
  final VoidCallback? onTap;

  /// Null shows no check mark: the row opens something instead.
  final bool? selected;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMatrixId = matrixId.isMatrixUserId;
    final profile = isMatrixId
        ? ref.watch(contactDisplayProvider(matrixId)).value
        : null;
    final avatar = isMatrixId
        ? ref.watch(contactAvatarProvider(matrixId))
        : null;
    final name = profile?.resolvedDisplayName ?? fallbackName ?? matrixId;
    final selected = this.selected;
    final item = LinagoraAvatarListItem(
      avatar: Avatar(mxContent: avatar, name: name),
      title: name,
      subtitle: subtitle,
      selected: selected ?? false,
      onTap: enabled ? onTap : null,
    );
    if (selected == null) return item;
    return Opacity(
      opacity: enabled ? 1 : LinagoraStateLayer.disabledContentOpacity,
      child: Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: [
          item,
          IgnorePointer(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: _CheckMark(checked: selected),
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckMark extends StatelessWidget {
  const _CheckMark({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: checked ? colors.primary : Colors.transparent,
        border: Border.all(
          color: checked ? colors.primary : colors.outline,
          width: 2,
        ),
      ),
      child: checked
          ? Icon(Icons.check, size: 16, color: colors.onPrimary)
          : null,
    );
  }
}
