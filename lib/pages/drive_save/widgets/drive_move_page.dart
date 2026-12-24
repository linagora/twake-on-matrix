import 'dart:async';

import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_state_layer.dart';
import 'package:twake_chat/domain/drive/entities/drive_move_request.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_folder_picker_failed.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_drive_picker/core.dart' show WorkplaceIntent;
import 'package:twake_drive_picker/ui.dart';

class DriveMovePage extends StatefulWidget {
  const DriveMovePage({
    super.key,
    required this.request,
    required this.onDisposed,
  });

  static const busyLimit = Duration(seconds: 30);

  static MaterialPageRoute<DriveOrganizeOutcome> route(
    DriveMoveRequest request, {
    required ValueChanged<DriveOrganizeOutcome> onDisposed,
  }) => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => DriveMovePage(request: request, onDisposed: onDisposed),
  );

  final DriveMoveRequest request;
  final ValueChanged<DriveOrganizeOutcome> onDisposed;

  @override
  State<DriveMovePage> createState() => _DriveMovePageState();
}

enum _Leaving { cancels, isBlocked, isUnconfirmed }

class _DriveMovePageState extends State<DriveMovePage> {
  _Leaving _leaving = _Leaving.cancels;
  Timer? _busyTimer;

  @override
  void dispose() {
    _busyTimer?.cancel();
    widget.onDisposed(
      _leaving == _Leaving.cancels
          ? const DriveOrganizeCancelled()
          : const DriveOrganizeUnknown(),
    );
    super.dispose();
  }

  void _onBusyChanged(bool isBusy) {
    _busyTimer?.cancel();
    if (isBusy) {
      _busyTimer = Timer(
        DriveMovePage.busyLimit,
        () => setState(() => _leaving = _Leaving.isUnconfirmed),
      );
    }
    setState(() => _leaving = isBusy ? _Leaving.isBlocked : _Leaving.cancels);
  }

  void _leave() => switch (_leaving) {
    _Leaving.cancels => _close(const DriveOrganizeCancelled()),
    _Leaving.isBlocked => null,
    _Leaving.isUnconfirmed => _close(const DriveOrganizeUnknown()),
  };

  void _close(DriveOrganizeOutcome outcome) {
    if (!mounted) return;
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
    final intent = widget.request.intent;
    final disabledColor = Theme.of(context).colorScheme.onSurface.withValues(
      alpha: LinagoraStateLayer.disabledContentOpacity,
    );
    return PopScope(
      canPop: _leaving == _Leaving.cancels,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : _leave(),
      child: Scaffold(
        appBar: TwakeAppBar(
          title: l10n.organizeInDrive,
          context: context,
          leading: IconButton(
            icon: const CloseButtonIcon(),
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            style: ButtonStyle(
              iconColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.disabled)
                    ? disabledColor
                    : null,
              ),
            ),
            onPressed: _leaving == _Leaving.isBlocked ? null : _leave,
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
            fileIds: widget.request.fileIds,
            confirmLabel: l10n.driveFolderConfirm,
            onBusyChanged: _onBusyChanged,
            onOutcome: (outcome) => _close(_outcomeOf(outcome)),
          ),
        ),
      ),
    );
  }
}
