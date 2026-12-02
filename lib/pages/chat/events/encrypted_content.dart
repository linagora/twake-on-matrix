import 'package:twake_chat/pages/chat/events/button_content.dart';
import 'package:twake_chat/pages/chat/events/button_content_style.dart';
import 'package:twake_chat/pages/chat/events/encrypted_mixin.dart';
import 'package:twake_chat/pages/chat/optional_selection_container_disabled.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/undecryptable_help_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class EncryptedContent extends StatelessWidget with EncryptedMixin {
  final Event event;

  const EncryptedContent({super.key, required this.event});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return OptionalSelectionContainerDisabled(
      isEnabled: PlatformInfos.isDesktop,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ButtonContent(
            onTap: () => verifyOrRequestKey(context, event),
            icon: Icons.lock,
            title: l10n.thisMessageHasBeenEncrypted,
          ),
          Padding(
            padding: ButtonContentStyle.parentPadding,
            child: Text(
              event.undecryptableHelp(l10n),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
