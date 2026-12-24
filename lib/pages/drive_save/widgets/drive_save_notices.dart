import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/drive/entities/drive_move_request.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_folder_picker_failed.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/drive_save/drive_save_toast_text.dart';
import 'package:twake_chat/pages/drive_save/drive_organize_controller.dart';
import 'package:twake_chat/pages/drive_save/providers/drive_save_batch.provider.dart';
import 'package:twake_chat/pages/drive_save/states/drive_organize_state.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_batch.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_move_page.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

class DriveSaveNotices extends ConsumerStatefulWidget {
  const DriveSaveNotices({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  static const savedToastDuration = Duration(seconds: 8);

  static const openingToastLimit = Duration(minutes: 5);

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<DriveSaveNotices> createState() => _DriveSaveNoticesState();
}

class _DriveSaveNoticesState extends ConsumerState<DriveSaveNotices> {
  static const _text = DriveSaveToastText();

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _toast;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _openingToast;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _organizeToast;
  DriveSaveBatch? _heldBatch;

  @override
  Widget build(BuildContext context) {
    ref.listen(driveSaveBatchProvider, (_, batch) {
      if (batch != null) _onBatch(batch);
    });
    ref.listen(
      driveOrganizeControllerProvider,
      (_, state) => _onOrganize(state),
    );
    ref.listen(activeUserIdProvider, (_, _) => _onAccountSwitch());
    return widget.child;
  }

  bool get _holdsBatches =>
      _organizeToast != null ||
      switch (ref.read(driveOrganizeControllerProvider)) {
        DriveOrganizeOpeningFolders() || DriveOrganizeChoosingFolder() => true,
        DriveOrganizeIdle() ||
        DriveOrganizeSucceeded() ||
        DriveOrganizeReplacedFiles() ||
        DriveOrganizeUnsuccessful() ||
        DriveOrganizeUnconfirmed() => false,
      };

  void _onBatch(DriveSaveBatch batch) {
    if (_holdsBatches) {
      _heldBatch = _heldBatch?.followedBy(batch) ?? batch;
    } else {
      _showBatch(batch);
    }
  }

  void _releaseHeldBatch() {
    final batch = _heldBatch;
    if (batch == null || _holdsBatches) return;
    _heldBatch = null;
    _showBatch(batch);
  }

  void _onAccountSwitch() {
    _heldBatch = null;
    _organizeToast = null;
    _openingToast = null;
    _dismissToast();
  }

  void _showBatch(DriveSaveBatch batch) {
    final l10n = L10n.of(context)!;
    final saved = batch.saved.values.toList();
    final allSaved = batch.failed.isEmpty && batch.unconfirmed.isEmpty;
    _toast = TwakeSnackBar.show(
      context,
      _text.ofBatch(l10n, batch),
      kind: allSaved ? TwakeToastKind.success : TwakeToastKind.error,
      duration: saved.isEmpty ? null : DriveSaveNotices.savedToastDuration,
      action: saved.isEmpty
          ? null
          : TwakeToastAction(
              label: l10n.organizeInDrive,
              onPressed: () => _organize(saved),
            ),
    );
  }

  void _onOrganize(DriveOrganizeState state) {
    final l10n = L10n.of(context)!;
    if (state is! DriveOrganizeOpeningFolders) _dismissOpeningToast();
    switch (state) {
      case DriveOrganizeOpeningFolders():
        _toast = _openingToast = TwakeSnackBar.show(
          context,
          l10n.driveOpeningFolders,
          kind: TwakeToastKind.info,
          duration: DriveSaveNotices.openingToastLimit,
        );
      case DriveOrganizeChoosingFolder(:final request):
        unawaited(_openFolderPicker(request));
      case DriveOrganizeSucceeded(:final file, :final count):
        _showOrganizeResult(
          _text.ofMoved(l10n, file, count),
          kind: TwakeToastKind.success,
        );
      case DriveOrganizeReplacedFiles(:final file, :final count, :final total):
        _showOrganizeResult(
          _text.ofMovedWithReplacement(l10n, file, count: count, total: total),
          kind: TwakeToastKind.info,
        );
      case DriveOrganizeUnsuccessful(:final files):
        _showOrganizeResult(
          l10n.driveOrganizeFailed(files.length),
          kind: TwakeToastKind.error,
          action: _retry(l10n, files),
        );
      case DriveOrganizeUnconfirmed(:final count):
        _showOrganizeResult(
          l10n.driveOrganizeUnconfirmed(count),
          kind: TwakeToastKind.info,
        );
      case DriveOrganizeIdle():
        _releaseHeldBatch();
    }
  }

  TwakeToastAction _retry(L10n l10n, List<DriveSavedFile> files) =>
      TwakeToastAction(label: l10n.retry, onPressed: () => _organize(files));

  void _showOrganizeResult(
    String message, {
    required TwakeToastKind kind,
    TwakeToastAction? action,
  }) {
    final toast = _toast = _organizeToast = TwakeSnackBar.show(
      context,
      message,
      kind: kind,
      action: action,
    );
    if (toast == null) return _releaseHeldBatch();
    unawaited(
      TwakeSnackBar.whenNoneLeft().then((_) {
        if (!mounted || !identical(_organizeToast, toast)) return;
        _organizeToast = null;
        _releaseHeldBatch();
      }),
    );
  }

  void _organize(List<DriveSavedFile> files) => unawaited(
    ref.read(driveOrganizeControllerProvider.notifier).organize(files),
  );

  void _dismissToast() {
    final toast = _toast;
    _toast = null;
    _dismiss(toast);
  }

  void _dismissOpeningToast() {
    final toast = _openingToast;
    _openingToast = null;
    _dismiss(toast);
  }

  void _dismiss(
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? toast,
  ) {
    if (toast == null) return;
    TwakeSnackBar.dismiss(ScaffoldMessenger.of(context), toast);
  }

  Future<void> _openFolderPicker(DriveMoveRequest request) async {
    final organizer = ref.read(driveOrganizeControllerProvider.notifier);
    final navigator = widget.navigatorKey.currentState;
    if (navigator == null) {
      organizer.completeOrganize(
        request,
        const DriveOrganizeFailed(DriveFolderPickerFailed()),
      );
      return;
    }
    late final ProviderSubscription<bool> waiting;
    void complete(DriveOrganizeOutcome outcome) {
      waiting.close();
      organizer.completeOrganize(request, outcome);
    }

    final route = DriveMovePage.route(request, onDisposed: complete);
    waiting = ref.listenManual(
      driveOrganizeControllerProvider.select(
        (state) => state == DriveOrganizeState.choosingFolder(request),
      ),
      (_, isWaiting) {
        if (!isWaiting && route.isActive) navigator.removeRoute(route);
      },
    );
    unawaited(
      route.completed.then((_) => complete(const DriveOrganizeCancelled())),
    );
    final outcome = await navigator.push(route);
    if (outcome != null) complete(outcome);
  }
}
