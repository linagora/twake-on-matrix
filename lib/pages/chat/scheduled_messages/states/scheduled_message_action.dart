import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

enum ScheduledMessageAction {
  edit,
  changeTime,
  sendNow,
  cancel;

  String title(L10n l10n) => switch (this) {
    edit => l10n.edit,
    changeTime => l10n.scheduledChangeTime,
    sendNow => l10n.scheduledSendNow,
    cancel => l10n.cancel,
  };

  IconData get icon => switch (this) {
    edit => Icons.edit_outlined,
    changeTime => Icons.schedule,
    sendNow => Icons.send_outlined,
    cancel => Icons.delete_outlined,
  };
}
