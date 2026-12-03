import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';

class ChatListHeaderStyle {
  static ResponsiveUtils responsive = getIt.get<ResponsiveUtils>();

  static const double searchBarContainerHeight = 57.0;
  static const double searchIconSize = 24.0;

  static const EdgeInsetsDirectional searchInputPadding =
      EdgeInsetsDirectional.only(start: 16, end: 16, bottom: 8);

  /// The thin search field of the collapsing style, and the room it takes
  /// with its padding.
  static const double collapsingSearchFieldHeight = 40;
  static double get collapsingSearchExtent =>
      collapsingSearchFieldHeight + searchInputPadding.vertical;

  static const double newChatCapsuleSize = 40;
  static const double newChatCapsuleEnd = 16;
  static const double newChatCapsuleBottom = 4;
  static const double newChatCapsuleGap = 8;
}
