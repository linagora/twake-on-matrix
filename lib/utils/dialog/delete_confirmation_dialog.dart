import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';

/// Asks before deleting messages. `ConfirmationDialogBuilder` fixes both its
/// spacing and Cancel above the action, hence a dialog of its own.
Future<ConfirmResult> showDeleteConfirmationDialog({
  required BuildContext context,
  required String title,
  required List<Event> events,
}) async {
  final result = await showModal<ConfirmResult>(
    context: context,
    builder: (_) => DeleteConfirmationDialog(
      key: TwakeDialog.showConfirmAlertDialogKey,
      title: title,
      // An event that failed to send is only removed from this device.
      appliesToEveryone: !events.every((event) => event.status.isError),
    ),
  );
  return result ?? ConfirmResult.cancel;
}

class DeleteConfirmationDialog extends StatelessWidget {
  final String title;
  final bool appliesToEveryone;

  const DeleteConfirmationDialog({
    super.key,
    required this.title,
    required this.appliesToEveryone,
  });

  static const double _maxWidth = 421;
  static const double _closeButtonSpace = 24;
  static const Size _buttonSize = Size.fromHeight(48);

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    final colors = LinagoraSysColors.material();
    final showCloseButton = PlatformInfos.isDesktop;

    return Dialog(
      backgroundColor: colors.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: showCloseButton ? _closeButtonSpace : 0,
                    ),
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: textTheme.headlineSmall?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  if (appliesToEveryone) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.deleteMessageConfirmationBody,
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: _buttonSize,
                      shape: const StadiumBorder(),
                      backgroundColor: colors.error,
                    ),
                    onPressed: () =>
                        Navigator.of(context).pop(ConfirmResult.ok),
                    child: Text(
                      l10n.delete,
                      style: textTheme.labelLarge?.copyWith(
                        color: colors.onError,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: _buttonSize,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () =>
                        Navigator.of(context).pop(ConfirmResult.cancel),
                    child: Text(
                      l10n.cancel,
                      style: textTheme.labelLarge?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (showCloseButton)
              const PositionedDirectional(top: 8, end: 8, child: CloseButton()),
          ],
        ),
      ),
    );
  }
}
