import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:matrix/matrix.dart';

enum MessageContextMenuAction {
  reply,
  startThread,
  moveToThread,
  forward,
  copy,
  copyLink,
  translate,
  report,
  edit,
  editHistory,
  delete,
  select,

  /// Select mode with every image of an album.
  selectAll,
  pin,
  save,
  unsave,
  seenBy,
  saveToDownload,
  saveToGallery,
  saveToDrive,
  trySendAgain,
  endPoll;

  static List<List<MessageContextMenuAction>> pagesOf(
    List<MessageContextMenuAction> actions,
  ) {
    final morePage = [
      ...actions.where(
        (action) =>
            action.isOnMorePage && action != MessageContextMenuAction.report,
      ),
      ...actions.where((action) => action == MessageContextMenuAction.report),
    ];
    if (morePage.isEmpty) return [actions];
    final everyPage = actions.where((action) => action.isOnEveryPage);
    final firstPage = actions.where(
      (action) => !action.isOnMorePage && !action.isOnEveryPage,
    );
    return [
      [...firstPage, ...everyPage],
      [...morePage, ...everyPage],
    ];
  }

  bool get isOnMorePage => switch (this) {
    MessageContextMenuAction.copyLink ||
    MessageContextMenuAction.editHistory ||
    MessageContextMenuAction.seenBy ||
    MessageContextMenuAction.save ||
    MessageContextMenuAction.unsave ||
    MessageContextMenuAction.pin ||
    MessageContextMenuAction.select ||
    MessageContextMenuAction.selectAll ||
    MessageContextMenuAction.saveToDownload ||
    MessageContextMenuAction.saveToGallery ||
    MessageContextMenuAction.saveToDrive ||
    MessageContextMenuAction.moveToThread ||
    MessageContextMenuAction.report => true,
    MessageContextMenuAction.reply ||
    MessageContextMenuAction.startThread ||
    MessageContextMenuAction.forward ||
    MessageContextMenuAction.copy ||
    MessageContextMenuAction.translate ||
    MessageContextMenuAction.edit ||
    MessageContextMenuAction.trySendAgain ||
    MessageContextMenuAction.endPoll ||
    MessageContextMenuAction.delete => false,
  };

  bool get isOnEveryPage => this == MessageContextMenuAction.delete;

  bool get keepsImageColors => this == MessageContextMenuAction.saveToDrive;

  void onTap(BuildContext context) {
    switch (this) {
      case MessageContextMenuAction.reply:
        Navigator.of(context).pop('reply');
        break;
      case MessageContextMenuAction.startThread:
        Navigator.of(context).pop('startThread');
        break;
      case MessageContextMenuAction.moveToThread:
        Navigator.of(context).pop('moveToThread');
        break;
      case MessageContextMenuAction.forward:
        Navigator.of(context).pop('forward');
        break;
      case MessageContextMenuAction.copy:
        Navigator.of(context).pop('copy');
        break;
      case MessageContextMenuAction.copyLink:
        Navigator.of(context).pop('copyLink');
        break;
      case MessageContextMenuAction.translate:
        Navigator.of(context).pop('translate');
        break;
      case MessageContextMenuAction.report:
        Navigator.of(context).pop('report');
        break;
      case MessageContextMenuAction.select:
        Navigator.of(context).pop('select');
        break;
      case MessageContextMenuAction.selectAll:
        Navigator.of(context).pop('selectAll');
        break;
      case MessageContextMenuAction.pin:
        Navigator.of(context).pop('pin');
        break;
      case MessageContextMenuAction.save:
        Navigator.of(context).pop('save');
        break;
      case MessageContextMenuAction.unsave:
        Navigator.of(context).pop('unsave');
        break;
      case MessageContextMenuAction.seenBy:
        Navigator.of(context).pop('seenBy');
        break;
      case MessageContextMenuAction.saveToDownload:
        Navigator.of(context).pop('saveToDownload');
        break;
      case MessageContextMenuAction.saveToGallery:
        Navigator.of(context).pop('saveToGallery');
        break;
      case MessageContextMenuAction.saveToDrive:
        Navigator.of(context).pop('saveToDrive');
        break;
      case MessageContextMenuAction.edit:
        Navigator.of(context).pop('edit');
        break;
      case MessageContextMenuAction.editHistory:
        Navigator.of(context).pop('editHistory');
        break;
      case MessageContextMenuAction.delete:
        Navigator.of(context).pop('delete');
        break;
      case MessageContextMenuAction.trySendAgain:
        Navigator.of(context).pop('trySendAgain');
        break;
      case MessageContextMenuAction.endPoll:
        Navigator.of(context).pop('endPoll');
        break;
    }
  }

  String getTitle(BuildContext context, Event event) {
    switch (this) {
      case MessageContextMenuAction.reply:
        return L10n.of(context)!.reply;
      case MessageContextMenuAction.startThread:
        return L10n.of(context)!.startThread;
      case MessageContextMenuAction.moveToThread:
        return L10n.of(context)!.moveToThread;
      case MessageContextMenuAction.forward:
        return L10n.of(context)!.forward;
      case MessageContextMenuAction.copy:
        return L10n.of(context)!.copy;
      case MessageContextMenuAction.copyLink:
        return L10n.of(context)!.copyLink;
      case MessageContextMenuAction.translate:
        return L10n.of(context)!.translateMessage;
      case MessageContextMenuAction.report:
        return L10n.of(context)!.report;
      case MessageContextMenuAction.select:
        return L10n.of(context)!.select;
      case MessageContextMenuAction.selectAll:
        return L10n.of(context)!.selectAllImages;
      case MessageContextMenuAction.pin:
        return event.isPinned ? L10n.of(context)!.unpin : L10n.of(context)!.pin;
      case MessageContextMenuAction.save:
        return L10n.of(context)!.saveMessage;
      case MessageContextMenuAction.unsave:
        return L10n.of(context)!.unsaveMessage;
      case MessageContextMenuAction.seenBy:
        return L10n.of(context)!.seenBy;
      case MessageContextMenuAction.saveToDownload:
        return PlatformInfos.isIOS
            ? L10n.of(context)!.saveFile
            : L10n.of(context)!.saveToDownloads;
      case MessageContextMenuAction.saveToGallery:
        return L10n.of(context)!.saveToGallery;
      case MessageContextMenuAction.saveToDrive:
        return L10n.of(context)!.saveToDrive;
      case MessageContextMenuAction.edit:
        return L10n.of(context)!.edit;
      case MessageContextMenuAction.editHistory:
        return L10n.of(context)!.editHistory;
      case MessageContextMenuAction.delete:
        return L10n.of(context)!.delete;
      case MessageContextMenuAction.trySendAgain:
        return L10n.of(context)!.tryToSendAgain;
      case MessageContextMenuAction.endPoll:
        return L10n.of(context)!.endPoll;
    }
  }

  Color? getIconColor(BuildContext context, Event event) {
    if (this == MessageContextMenuAction.delete) {
      return Theme.of(context).colorScheme.error;
    }
    return null;
  }

  IconData? getIcon(Event event) {
    switch (this) {
      case MessageContextMenuAction.reply:
        return null;
      case MessageContextMenuAction.startThread:
        return null;
      case MessageContextMenuAction.moveToThread:
        return Icons.drive_file_move_outline;
      case MessageContextMenuAction.forward:
        return Icons.shortcut;
      case MessageContextMenuAction.copy:
        return Icons.content_copy;
      case MessageContextMenuAction.copyLink:
        return Icons.link;
      case MessageContextMenuAction.translate:
        return Icons.translate;
      case MessageContextMenuAction.report:
        return Icons.flag_outlined;
      case MessageContextMenuAction.select:
        return Icons.check_circle_outline_outlined;
      case MessageContextMenuAction.selectAll:
        return Icons.library_add_check_outlined;
      case MessageContextMenuAction.pin:
        return event.isPinned ? null : Icons.push_pin_outlined;
      case MessageContextMenuAction.save:
        return Icons.bookmark_border;
      case MessageContextMenuAction.unsave:
        return Icons.bookmark;
      case MessageContextMenuAction.seenBy:
        return Icons.done_all;
      case MessageContextMenuAction.saveToDownload:
        return Icons.download_outlined;
      case MessageContextMenuAction.saveToGallery:
        return Icons.save_outlined;
      case MessageContextMenuAction.saveToDrive:
        return null;
      case MessageContextMenuAction.edit:
        return Icons.edit_outlined;
      case MessageContextMenuAction.editHistory:
        return Icons.history;
      case MessageContextMenuAction.delete:
        return Icons.delete_outlined;
      case MessageContextMenuAction.trySendAgain:
        return Icons.refresh;
      case MessageContextMenuAction.endPoll:
        return Icons.stop_circle_outlined;
    }
  }

  String? imagePath(Event event) {
    switch (this) {
      case MessageContextMenuAction.pin:
        return event.isPinned ? Assets.images.icUnpin.path : null;
      case MessageContextMenuAction.reply:
        return Assets.images.icReply.path;
      case MessageContextMenuAction.startThread:
        return Assets.images.icThread.path;
      case MessageContextMenuAction.saveToDrive:
        return Assets.images.icTwakeDrive.path;
      case MessageContextMenuAction.moveToThread:
      case MessageContextMenuAction.forward:
      case MessageContextMenuAction.edit:
      case MessageContextMenuAction.editHistory:
      case MessageContextMenuAction.seenBy:
      case MessageContextMenuAction.copy:
      case MessageContextMenuAction.copyLink:
      case MessageContextMenuAction.translate:
      case MessageContextMenuAction.report:
      case MessageContextMenuAction.select:
      case MessageContextMenuAction.selectAll:
      case MessageContextMenuAction.save:
      case MessageContextMenuAction.unsave:
      case MessageContextMenuAction.saveToDownload:
      case MessageContextMenuAction.saveToGallery:
      case MessageContextMenuAction.delete:
      case MessageContextMenuAction.trySendAgain:
      case MessageContextMenuAction.endPoll:
        return null;
    }
  }
}
