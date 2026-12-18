import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';

class ChatLoadingViewStyle {
  static const EdgeInsetsDirectional receivedPadding =
      EdgeInsetsDirectional.only(start: 8, end: 16);

  static const EdgeInsetsDirectional ownPadding = EdgeInsetsDirectional.only(
    start: 16,
    end: 8,
  );

  static const double sameSenderGap = LinagoraSpacing.base / 2;

  static const double otherSenderGap = LinagoraSpacing.base;

  static const double oneLineBubbleHeight = 36;

  static const double lineHeight = 20;

  static const double senderNameHeight = 22;

  static const double avatarSize = MessageStyle.avatarSize;

  static const double avatarGap = 8;

  static const double dateWidth = 72;

  static const double dateHeight = 12;

  static const EdgeInsets datePadding = EdgeInsets.only(top: 16, bottom: 8);
}
