import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/archive/providers/archive_controller.dart';
import 'package:twake_chat/pages/archive/states/archive_state.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

class ArchiveActions {
  const ArchiveActions(this._context, this._ref);

  final BuildContext _context;
  final WidgetRef _ref;

  ArchiveController get _controller =>
      _ref.read(archiveControllerProvider.notifier);

  Future<void> rejoin(ArchiveEntry room, String? accountId) async {
    final result = await _controller.rejoin(room.roomId, accountId: accountId);
    if (!_context.mounted) return;
    if (result == ArchiveActionResult.done) {
      unawaited(RoomRoute(roomid: room.roomId).push(_context));
      return;
    }
    _report(result);
  }

  Future<void> forget(ArchiveEntry room, String? accountId) async {
    final l10n = L10n.of(_context)!;
    final confirmed = await showConfirmAlertDialog(
      useRootNavigator: false,
      context: _context,
      title: l10n.forgetRoomTitle(room.displayName),
      message: l10n.forgetRoomDescription,
      okLabel: l10n.forget,
      cancelLabel: l10n.cancel,
    );
    if (confirmed != ConfirmResult.ok || !_context.mounted) return;
    final result = await _controller.forget(room.roomId, accountId: accountId);
    if (_context.mounted) _report(result);
  }

  Future<void> clear(String? accountId) async {
    final l10n = L10n.of(_context)!;
    final confirmed = await showConfirmAlertDialog(
      useRootNavigator: false,
      context: _context,
      title: l10n.areYouSure,
      message: l10n.clearArchive,
      okLabel: l10n.yes,
      cancelLabel: l10n.cancel,
    );
    if (confirmed != ConfirmResult.ok || !_context.mounted) return;
    final result = await _controller.clear(accountId: accountId);
    if (_context.mounted) _report(result);
  }

  void _report(ArchiveActionResult result) {
    final l10n = L10n.of(_context)!;
    switch (result) {
      case ArchiveActionResult.rejoinedNotSynced:
        TwakeSnackBar.show(
          _context,
          l10n.rejoinedChatShowsSoon,
          kind: TwakeToastKind.info,
        );
      case ArchiveActionResult.invitationRequired:
        TwakeSnackBar.showError(_context, l10n.needNewInvitationToRejoin);
      case ArchiveActionResult.failed:
        TwakeSnackBar.showError(_context, l10n.oopsSomethingWentWrong);
      case ArchiveActionResult.done || ArchiveActionResult.ignored:
        return;
    }
  }
}
