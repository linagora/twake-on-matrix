import 'dart:async';

import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/exception/leave_room_exception.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

mixin LeaveChatMixin {
  static const _leftRoomSyncTimeout = Duration(seconds: 10);

  Future<void> leaveChat(BuildContext context, Room? room) async {
    if (!context.mounted) {
      return;
    }

    try {
      if (room == null) {
        throw RoomNullException();
      }

      final keeper = ProviderScope.containerOf(
        context,
        listen: false,
      ).read(archivedRoomsKeeperProvider);
      final confirmResult = await showConfirmAlertDialog(
        context: context,
        title: L10n.of(context)!.leaveChatTitle,
        message: L10n.of(context)!.leaveChatDescription,
        okLabel: L10n.of(context)!.leave,
        cancelLabel: L10n.of(context)!.cancel,
        showCloseButton: PlatformInfos.isDesktop,
      );
      if (confirmResult == ConfirmResult.cancel) return;

      final isDirectInvitation =
          room.isDirectChat && room.membership == Membership.invite;
      final isDirectConversation = room.isDirectChat && !isDirectInvitation;
      final result = await TwakeDialog.showFutureLoadingDialogFullScreen(
        future: () async {
          await room.leave();
          if (isDirectConversation) await _waitUntilLeft(room);
        },
      );

      if (result.error != null) return;

      if (isDirectInvitation) {
        try {
          await room.client.forgetRoom(room.id);
          await keeper.dropForgotten(room.client, room.id);
        } catch (e) {
          Logs().e('LeaveChatMixin::leaveChat(): forgetRoom failed - $e');
        }
      }

      if (!context.mounted) {
        return;
      }

      const RoomsRoute().go(context);
    } on RoomNullException catch (e) {
      Logs().e('LeaveChatMixin::leaveChat(): - RoomNullException - $e');
      if (!context.mounted) {
        return;
      }

      TwakeSnackBar.show(context, L10n.of(context)!.leaveChatFailed);
    } catch (e) {
      Logs().e('LeaveChatMixin::leaveChat(): - error: $e');
      if (!context.mounted) {
        return;
      }

      TwakeSnackBar.show(context, L10n.of(context)!.leaveChatFailed);
    }
  }

  Future<void> _waitUntilLeft(Room room) async {
    final client = room.client;
    bool isLeft() => client.getRoomById(room.id)?.membership != Membership.join;
    if (isLeft()) return;
    try {
      await client.onSync.stream
          .firstWhere((_) => isLeft())
          .timeout(_leftRoomSyncTimeout);
    } on TimeoutException catch (e) {
      Logs().w('LeaveChatMixin: left room not synced', e);
    }
  }
}
