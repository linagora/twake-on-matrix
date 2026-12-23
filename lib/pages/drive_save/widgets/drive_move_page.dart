import 'package:flutter/material.dart';
import 'package:twake_chat/domain/drive/entities/drive_move_request.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_folder_picker_failed.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_drive_picker/core.dart' show WorkplaceIntent;
import 'package:twake_drive_picker/ui.dart';

class DriveMovePage extends StatelessWidget {
  const DriveMovePage({super.key, required this.request});

  static Route<DriveOrganizeOutcome> route(DriveMoveRequest request) =>
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => DriveMovePage(request: request),
      );

  final DriveMoveRequest request;

  void _close(BuildContext context, DriveOrganizeOutcome outcome) {
    if (!context.mounted) return;
    final route = ModalRoute.of<DriveOrganizeOutcome>(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    route.isCurrent
        ? navigator.pop(outcome)
        : navigator.removeRoute(route, outcome);
  }

  DriveOrganizeOutcome _outcomeOf(DriveMoveOutcome outcome) =>
      switch (outcome) {
        DriveMoved(:final name, :final path, :final count) => DriveOrganized(
          DriveOrganizedFile(name: name, path: path),
          count: count,
        ),
        DriveMoveCancelled() => const DriveOrganizeCancelled(),
        DriveMoveUnknown() => const DriveOrganizeUnknown(),
        DriveMoveFailed() => const DriveOrganizeFailed(
          DriveFolderPickerFailed(),
        ),
      };

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final intent = request.intent;
    return Scaffold(
      appBar: TwakeAppBar(
        title: l10n.organizeInDrive,
        context: context,
        leading: CloseButton(
          onPressed: () => _close(context, const DriveOrganizeCancelled()),
        ),
      ),
      body: SafeArea(
        top: false,
        child: DriveMoveView(
          key: ValueKey(intent.intentId),
          intent: WorkplaceIntent(
            intentId: intent.intentId,
            intentUrl: intent.intentUrl,
            client: intent.client,
          ),
          fileIds: request.fileIds,
          confirmLabel: l10n.driveFolderConfirm,
          onOutcome: (outcome) => _close(context, _outcomeOf(outcome)),
        ),
      ),
    );
  }
}
