import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_ref_colors.dart';
import 'package:linagora_design_flutter/style/linagora_text_style.dart';

class SeenBySheetStyle {
  static TextStyle get lastSeenTextStyle => LinagoraTextStyle.material()
      .bodySmall
      .copyWith(color: LinagoraRefColors.material().neutral[50]);
}
