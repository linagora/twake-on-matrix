import 'package:twake_chat/pages/chat_list/room_list_filter/room_list_filter_style.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_style.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills_style.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class ChatListViewStyle {
  static final responsiveUtils = getIt.get<ResponsiveUtils>();

  static const double editIconSize = 18.0;

  /// The title of a section of the room order « sections ».
  static const EdgeInsetsDirectional paddingSectionTitle =
      EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4);

  static const double _audioPlayerHeight = 40;

  static Size preferredSizeAppBar(
    BuildContext context, {
    required bool isSingleColumn,
    bool? hasAudioEvent,
  }) {
    final double audioPlayer = hasAudioEvent == true ? _audioPlayerHeight : 0;
    if (!isSingleColumn) {
      return Size.fromHeight(120 + RoomListFilterStyle.height + audioPlayer);
    }
    return Size.fromHeight(
      TwakeAppBarStyle.phoneToolbarHeight +
          FilterPillsStyle.height +
          audioPlayer,
    );
  }

  // Slidable Ratio of one slidable item
  static const double slidableSizeRatio = 0.23;

  static double slidableExtentRatio(int slidablesLength) {
    return slidableSizeRatio * slidablesLength;
  }

  static const EdgeInsets slidablePadding = EdgeInsets.all(4.0);
  static const double slidableIconTextGap = 4.0;

  static const double slidableIconSize = 24.0;

  /// The action that undoes a state is neutral, the one that sets it is
  /// coloured; the text takes the contrast colour of its background.
  static ({Color background, Color foreground}) pinSlidableColors(
    BuildContext context,
    bool isFavourite,
  ) {
    final tw = TwakeUiColors.of(context);
    return isFavourite
        ? (background: tw.secondary.main, foreground: tw.secondary.contrastText)
        : (background: tw.success.main, foreground: tw.success.contrastText);
  }

  static ({Color background, Color foreground}) readSlidableColors(
    BuildContext context,
    bool isUnread,
  ) {
    final tw = TwakeUiColors.of(context);
    return isUnread
        ? (background: tw.secondary.main, foreground: tw.secondary.contrastText)
        : (background: tw.info.main, foreground: tw.info.contrastText);
  }

  static ({Color background, Color foreground}) muteSlidableColors(
    BuildContext context,
    bool isMuted,
  ) {
    final tw = TwakeUiColors.of(context);
    return isMuted
        ? (background: tw.secondary.main, foreground: tw.secondary.contrastText)
        : (background: tw.primary.main, foreground: tw.primary.contrastText);
  }

  static double dividerHeight = 1.0;
  static double dividerIndent = 8.0;
  static double dividerThickness = 1.0;
}
