import 'dart:math';

import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:pull_down_button/pull_down_button.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_menu_backdrop.dart';
import 'package:twake_chat/pages/chat/events/message/message_pull_down_menu.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/states/scheduled_message_action.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_message_row.dart';

class ScheduledMessageMenu extends StatelessWidget {
  const ScheduledMessageMenu({
    super.key,
    required this.message,
    required this.isEncrypted,
    required this.isBusy,
  });

  final ScheduledMessage message;
  final bool isEncrypted;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).pop(),
      child: Stack(
        children: [
          const MessageMenuBackdrop(),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, safeArea) =>
                  Center(child: _menu(context, safeArea.maxHeight)),
            ),
          ),
        ],
      ),
    );
  }

  static const double _menuGap = 16;
  static const double _minPreviewHeight = 80;

  Widget _menu(BuildContext context, double safeHeight) =>
      ReactionsDialogWidget(
        reactionWidget: const SizedBox.shrink(),
        messageWidget: ScheduledMessageRow(message: message),
        contextMenuWidget: Padding(
          padding: const EdgeInsets.only(top: _menuGap),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: max(0, safeHeight - _menuGap - _minPreviewHeight),
            ),
            child: MessagePullDownMenu(
              items: [
                for (final action in ScheduledMessageAction.values)
                  _item(context, action),
              ],
            ),
          ),
        ),
      );

  PullDownMenuItem _item(BuildContext context, ScheduledMessageAction action) {
    final isCancel = action == ScheduledMessageAction.cancel;
    return PullDownMenuItem(
      title: action.title(L10n.of(context)!),
      icon: action.icon,
      iconColor: isCancel ? Theme.of(context).colorScheme.error : null,
      itemTheme: MessagePullDownMenu.itemTheme(
        context,
        isDestructive: isCancel,
      ),
      enabled: !isBusy && (isCancel || !isEncrypted),
      onTap: () => Navigator.of(context).pop(action),
    );
  }
}
