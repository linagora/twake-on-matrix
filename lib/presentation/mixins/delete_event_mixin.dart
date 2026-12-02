import 'dart:async';

import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/room/delete_event_state.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

mixin DeleteEventMixin {
  final deleteEventInteractor = getIt.get<DeleteEventInteractor>();
  StreamSubscription? _streamSubscription;

  Future<void> deleteEventAction(BuildContext context, Event event) async {
    final confirmResult = await _confirmDelete(
      context,
      L10n.of(context)!.deleteMessageConfirmationTitle,
    );
    if (confirmResult == ConfirmResult.cancel) return;
    _streamSubscription = deleteEventInteractor.execute(event).listen((state) {
      state.fold((failure) {
        if (failure is NoPermissionToDeleteEvent) {
          TwakeSnackBar.show(
            context,
            L10n.of(context)!.noDeletePermissionMessage,
          );
          return;
        }
        TwakeSnackBar.show(context, L10n.of(context)!.failedToDeleteMessage);
      }, (success) {});
    });
  }

  /// Deletes every image of an album after one confirmation, newest first:
  /// the oldest image draws the album, so the bubble and [context] stay
  /// until the last one and an error can still be shown.
  Future<void> deleteAlbumAction(
    BuildContext context,
    List<Event> events,
  ) async {
    // The bubble may be gone when the menu closes (its image was deleted).
    if (!context.mounted) return;
    final l10n = L10n.of(context)!;
    await _deleteEventsAfterConfirmation(
      context,
      events.reversed.toList(),
      l10n.deleteAlbumConfirmationTitle(events.length),
    );
  }

  Future<void> deleteEventsAction(
    BuildContext context,
    List<Event> events, {
    VoidCallback? onConfirmed,
  }) async {
    final l10n = L10n.of(context)!;
    await _deleteEventsAfterConfirmation(
      context,
      events,
      events.length == 1
          ? l10n.deleteMessageConfirmationTitle
          : l10n.deleteMessagesConfirmationTitle(events.length),
      onConfirmed: onConfirmed,
    );
  }

  Future<void> _deleteEventsAfterConfirmation(
    BuildContext context,
    List<Event> events,
    String title, {
    VoidCallback? onConfirmed,
  }) async {
    final l10n = L10n.of(context)!;
    final confirmResult = await _confirmDelete(context, title);
    if (confirmResult == ConfirmResult.cancel) return;
    onConfirmed?.call();
    var failureShown = false;
    for (final event in events) {
      final state = await deleteEventInteractor.execute(event).last;
      state.fold((failure) {
        if (failureShown || !context.mounted) return;
        failureShown = true;
        TwakeSnackBar.show(
          context,
          failure is NoPermissionToDeleteEvent
              ? l10n.noDeletePermissionMessage
              : l10n.failedToDeleteMessage,
        );
      }, (success) {});
    }
  }

  /// Asks before deleting: the one dialog of a message, an album, a selection.
  Future<ConfirmResult> _confirmDelete(BuildContext context, String title) {
    final l10n = L10n.of(context)!;
    return showConfirmAlertDialog(
      context: context,
      title: title,
      message: l10n.deleteMessageConfirmationBody,
      okLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      okLabelButtonColor: LinagoraSysColors.material().error,
      okTextColor: LinagoraSysColors.material().onError,
      isArrangeActionButtonsVertical: true,
      showCloseButton: PlatformInfos.isDesktop,
    );
  }

  void disposeDeleteEventMixin() {
    _streamSubscription?.cancel();
  }
}
