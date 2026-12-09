import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/pages/chat/events/message_content_style.dart';

final class MessageTimeStyle {
  static double get timelineLetterSpacing => 0.4;
  static double get paddingTimeAndIcon => 8;
  static const double seenByRowIconSize = 16;

  // Read ticks: primary when read, text.secondary otherwise (ReadTicks.tsx).
  // The members without a theme read the light design-system colours: use the
  // `Themed` ones. They stay until lib/pages/chat/seen_by_row.dart moves.
  static Color readReceiptColor(bool seenByOthers) => seenByOthers
      ? LinagoraSysColors.material().secondary
      : LinagoraRefColors.material().neutral[50]!;

  static Color seenByRowIconPrimaryColor(bool timelineOverlayMessage) =>
      timelineOverlayMessage ? Colors.white : readReceiptColor(true);

  static Color seenByRowIconSecondaryColor(
    bool timelineOverlayMessage,
    ColorScheme colorScheme,
  ) => timelineOverlayMessage ? colorScheme.onPrimary : readReceiptColor(false);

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
