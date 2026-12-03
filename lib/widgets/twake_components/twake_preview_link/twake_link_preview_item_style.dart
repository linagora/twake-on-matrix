import 'package:flutter/material.dart';

class TwakeLinkPreviewItemStyle {
  static const double radiusBorder = 8.0;

  static const double linkIconSize = 40;

  static const SizedBox skeletonizerTextPadding = SizedBox(height: 8.0);

  static const EdgeInsets paddingPreviewImage = EdgeInsets.only(left: 8.0);

  static const EdgeInsetsDirectional paddingTitle = EdgeInsetsDirectional.only(
    start: 8,
    end: 8,
    top: 8,
    bottom: 8,
  );

  static const EdgeInsetsDirectional paddingSiteName =
      EdgeInsetsDirectional.only(start: 8, end: 8, top: 8);

  static const EdgeInsetsDirectional paddingTitleBelowSiteName =
      EdgeInsetsDirectional.only(start: 8, end: 8, bottom: 8);

  static EdgeInsetsDirectional titlePadding({required bool withSiteName}) =>
      withSiteName ? paddingTitleBelowSiteName : paddingTitle;

  static int descriptionMaxLines({required bool withSiteName}) =>
      withSiteName ? 1 : 2;

  static const EdgeInsetsDirectional paddingSubtitle =
      EdgeInsetsDirectional.only(start: 8, end: 8, top: 2, bottom: 8);
  static const EdgeInsetsDirectional paddingWidgetNoPreview =
      EdgeInsetsDirectional.only(start: 8.0);

  static const EdgeInsetsDirectional paddingCleanRichText =
      EdgeInsetsDirectional.only(start: 8.0, end: 8.0, top: 8.0);

  static const double heightMxcImagePreview = 120;
  static const double maxHeightPreviewItem = 120;
}
