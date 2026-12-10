import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/platform_infos.dart';

enum SendMenuAction {
  sendWithoutSound;

  static List<SendMenuAction> offeredFor({
    required bool isThreadReply,
    required bool isEditing,
    required bool isCommand,
  }) {
    final isPlainMessage = !(isThreadReply || isEditing || isCommand);
    return [if (PlatformInfos.isMobile && isPlainMessage) sendWithoutSound];
  }

  String getTitle(BuildContext context) => switch (this) {
    sendWithoutSound => L10n.of(context)!.sendWithoutSound,
  };

  IconData getIcon() => switch (this) {
    sendWithoutSound => Icons.notifications_off_outlined,
  };
}
