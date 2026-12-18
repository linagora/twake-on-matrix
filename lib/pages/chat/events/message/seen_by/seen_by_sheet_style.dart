import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/style/linagora_text_style.dart';

class SeenBySheetStyle {
  static TextStyle lastSeenTextStyle(BuildContext context) =>
      LinagoraTextStyle.material().bodySmall.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
}
