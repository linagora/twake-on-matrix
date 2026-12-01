import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/model/chat/chat_details/chat_details_group_action.dart';
import 'package:flutter/material.dart';

class ChatDetailsShareAction implements ChatDetailsGroupAction {
  ChatDetailsShareAction({required this.onShare});

  final VoidCallback onShare;

  @override
  String getTitle(BuildContext context) {
    return L10n.of(context)!.share;
  }

  @override
  IconData get icon => Icons.share_outlined;

  @override
  VoidCallback get onTap => onShare;

  @override
  void Function(BuildContext context, TapDownDetails details)? get onTapDown =>
      null;
}
