import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/spacings/linagora_spacing.dart';

class ChatInputRowStyle {
  static final ResponsiveUtils responsiveUtils = getIt.get<ResponsiveUtils>();

  static const double chatInputRowWidth = 52.0;
  static const double chatInputRowHeight = LinagoraSpacing.base * 5;
  static const EdgeInsets chatInputRowPaddingMobile = EdgeInsets.only(
    left: LinagoraSpacing.base,
  );
  static const BorderRadius chatInputRowBorderRadius = BorderRadius.all(
    Radius.circular(25),
  );
  static const double chatInputRowPaddingBtnWeb = 10.0;
  static const double recorderWidth = 50;

  /// The modern composer of a wide screen: a rounded rectangle, the text
  /// above the row of tools.
  static const BorderRadius modernComposerBorderRadius = BorderRadius.all(
    Radius.circular(14),
  );
  static const EdgeInsets modernComposerFieldPadding = EdgeInsets.fromLTRB(
    12,
    2,
    12,
    0,
  );
  static const EdgeInsets chatInputRowMoreBtnMarginMobile = EdgeInsets.only(
    right: 4.0,
  );
  static const double chatInputRowMoreBtnSize = 24.0;
  static const EdgeInsets chatInputRowBtnMarginWeb = EdgeInsets.all(12.0);

  static const double sendIconBtnSize = 44.0;

  static const EdgeInsets sendIconPadding = EdgeInsets.only(left: 8);

  static EdgeInsetsDirectional contentPadding(BuildContext context) =>
      EdgeInsetsDirectional.only(
        top: responsiveUtils.isMobile(context) ? 7 : 12,
        bottom: responsiveUtils.isMobile(context) ? 7 : 12,
      );

  static const double inputComposerOpacity = 0.38;
}
