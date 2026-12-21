import 'package:twake_chat/pages/chat/chat_actions_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

enum PickerType {
  gallery,
  documents,
  location,
  contact;

  String getTitle(BuildContext context) {
    switch (this) {
      case PickerType.gallery:
        return L10n.of(context)!.gallery;
      case PickerType.documents:
        return L10n.of(context)!.documents;
      case PickerType.location:
        return L10n.of(context)!.location;
      case PickerType.contact:
        return L10n.of(context)!.contact;
    }
  }

  IconData getIcon() {
    switch (this) {
      case PickerType.gallery:
        return Icons.photo_outlined;
      case PickerType.documents:
        return Icons.attach_file;
      case PickerType.location:
        return Icons.my_location;
      case PickerType.contact:
        return Icons.person;
    }
  }

  Color getIconColor(BuildContext context) {
    switch (this) {
      case PickerType.gallery:
        return ChatActionsStyle.colorGalleryIcon(context);
      case PickerType.documents:
        return ChatActionsStyle.colorDocumentIcon(context);
      case PickerType.location:
        return ChatActionsStyle.colorLocationIcon(context);
      case PickerType.contact:
        return ChatActionsStyle.colorContactIcon(context);
    }
  }

  Color getBackgroundColor(BuildContext context) {
    switch (this) {
      case PickerType.gallery:
      case PickerType.documents:
        return ChatActionsStyle.colorBackgroundGalleryBottom(context);
      case PickerType.location:
        return ChatActionsStyle.colorBackgroundLocationBottom(context);
      case PickerType.contact:
        return ChatActionsStyle.colorBackgroundContactBottom(context);
    }
  }

  Color? getTextColor(BuildContext context) {
    switch (this) {
      case PickerType.gallery:
        return Theme.of(context).colorScheme.primary;
      case PickerType.documents:
        return Theme.of(context).colorScheme.onSurfaceVariant;
      case PickerType.location:
      case PickerType.contact:
        return Theme.of(context).colorScheme.onSurface;
    }
  }
}

/// Actions offered by the chat input-bar "+" popup menu on mobile.
enum AttachmentMenuAction {
  gallery,
  gif,
  document,
  camera,
  drive,
  poll,
  task;

  static List<AttachmentMenuAction> available({
    required bool driveEnabled,
    required bool gifEnabled,
    required bool allowsPoll,
    required bool allowsTask,
  }) => [
    for (final action in values)
      if ((action != drive || driveEnabled) &&
          (action != gif || gifEnabled) &&
          (action != poll || allowsPoll) &&
          (action != task || allowsTask))
        action,
  ];

  String getTitle(BuildContext context) {
    switch (this) {
      case AttachmentMenuAction.gallery:
        return L10n.of(context)!.gallery;
      case AttachmentMenuAction.gif:
        return L10n.of(context)!.gif;
      case AttachmentMenuAction.document:
        return L10n.of(context)!.documents;
      case AttachmentMenuAction.camera:
        return L10n.of(context)!.openCamera;
      case AttachmentMenuAction.drive:
        return L10n.of(context)!.addFromTwakeDrive;
      case AttachmentMenuAction.poll:
        return L10n.of(context)!.poll;
      case AttachmentMenuAction.task:
        return L10n.of(context)!.createTask;
    }
  }

  Widget buildIcon() {
    switch (this) {
      case AttachmentMenuAction.gallery:
        return const Icon(Icons.image_outlined);
      case AttachmentMenuAction.gif:
        return const Icon(Icons.gif_box_outlined);
      case AttachmentMenuAction.document:
        return const Icon(Icons.attach_file);
      case AttachmentMenuAction.camera:
        return const Icon(Icons.photo_camera_outlined);
      case AttachmentMenuAction.drive:
        return SvgPicture.asset(
          Assets.images.icTwakeDrive.path,
          width: 24,
          height: 24,
        );
      case AttachmentMenuAction.poll:
        return const Icon(Icons.poll_outlined);
      case AttachmentMenuAction.task:
        return const Icon(Icons.add_task);
    }
  }
}

enum ChatScrollState {
  scrolling,
  startScroll,
  endScroll;

  bool get isScrolling => this == ChatScrollState.scrolling;

  bool get isStartScroll => this == ChatScrollState.startScroll;

  bool get isEndScroll => this == ChatScrollState.endScroll;
}

enum ChatAppBarActions {
  info,
  report,
  saveToDownload,
  saveToGallery,
  jumpToDate,
  jumpToStart,
  leaveGroup;

  static List<ChatAppBarActions> normalMode({
    required bool isSupportChat,
    required bool isThread,
  }) => [
    if (!isSupportChat && !isThread) ...[jumpToDate, jumpToStart],
    if (!isSupportChat) leaveGroup,
  ];

  String getTitle(BuildContext context) {
    switch (this) {
      case ChatAppBarActions.info:
        return L10n.of(context)!.messageInfo;
      case ChatAppBarActions.report:
        return L10n.of(context)!.reportMessage;
      case ChatAppBarActions.saveToDownload:
        return L10n.of(context)!.saveToDownloads;
      case ChatAppBarActions.saveToGallery:
        return L10n.of(context)!.saveToGallery;
      case ChatAppBarActions.jumpToDate:
        return L10n.of(context)!.jumpToDate;
      case ChatAppBarActions.jumpToStart:
        return L10n.of(context)!.jumpToStart;
      case ChatAppBarActions.leaveGroup:
        return L10n.of(context)!.commandHint_leave;
    }
  }

  IconData getIcon() {
    switch (this) {
      case ChatAppBarActions.info:
        return Icons.info_outlined;
      case ChatAppBarActions.report:
        return Icons.flag_outlined;
      case ChatAppBarActions.saveToDownload:
        return Icons.download_outlined;
      case ChatAppBarActions.saveToGallery:
        return Icons.save_outlined;
      case ChatAppBarActions.jumpToDate:
        return Icons.calendar_today_outlined;
      case ChatAppBarActions.jumpToStart:
        return Icons.vertical_align_top;
      case ChatAppBarActions.leaveGroup:
        return Icons.logout_outlined;
    }
  }

  Color getColorIcon(BuildContext context) {
    switch (this) {
      case ChatAppBarActions.info:
      case ChatAppBarActions.saveToDownload:
      case ChatAppBarActions.saveToGallery:
      case ChatAppBarActions.report:
      case ChatAppBarActions.jumpToDate:
      case ChatAppBarActions.jumpToStart:
        return Theme.of(context).colorScheme.onSurface;
      case ChatAppBarActions.leaveGroup:
        return Theme.of(context).colorScheme.error;
    }
  }

  EdgeInsets getPaddingTitle() {
    return const EdgeInsets.only(left: 20);
  }
}
