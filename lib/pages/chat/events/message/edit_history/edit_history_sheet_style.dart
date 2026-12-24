import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/style/linagora_text_style.dart';

class EditHistorySheetStyle {
  static TextStyle bodyTextStyle(BuildContext context) =>
      LinagoraTextStyle.material().bodyMedium4.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      );

  static TextStyle timeTextStyle(BuildContext context) =>
      LinagoraTextStyle.material().bodySmall.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
}
