import 'package:flutter/material.dart';
import 'package:twake_chat/pages/chat/events/message_content_style.dart';

final class MessageTimeStyle {
  static double get timelineLetterSpacing => 0.4;
  static double get paddingTimeAndIcon => 8;
  static const double seenByRowIconSize = 16;

  static Color seenByRowIconPrimaryColorThemed(
    bool timelineOverlayMessage,
    ColorScheme colorScheme,
  ) => timelineOverlayMessage
      ? MessageContentStyle.onMediaColor
      : colorScheme.primary;

  static Color seenByRowIconSecondaryColorThemed(
    bool timelineOverlayMessage,
    ColorScheme colorScheme,
  ) => timelineOverlayMessage
      ? MessageContentStyle.onMediaColor
      : colorScheme.onSurfaceVariant;
}
