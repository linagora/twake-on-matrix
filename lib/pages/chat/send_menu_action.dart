import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/platform_infos.dart';

enum SendMenuAction {
  sendWithoutSound,
  scheduleMessage;

  static List<SendMenuAction> offeredFor({
    required bool isThreadReply,
    required bool isEditing,
    required bool isCommand,
    required bool canSchedule,
  }) {
    final isPlainMessage = !(isThreadReply || isEditing || isCommand);
    if (!PlatformInfos.isMobile || !isPlainMessage) return const [];
    return [sendWithoutSound, if (canSchedule) scheduleMessage];
  }

  String getTitle(BuildContext context) => switch (this) {
    sendWithoutSound => L10n.of(context)!.sendWithoutSound,
    scheduleMessage => L10n.of(context)!.scheduleMessage,
  };

  IconData getIcon() => switch (this) {
    sendWithoutSound => Icons.notifications_off_outlined,
    scheduleMessage => Icons.schedule_send_outlined,
  };
}
