import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:twake_chat/data/memory/mxc_image_cache_manager.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/widgets/avatar/avatar_style.dart';
import 'package:twake_chat/widgets/mxc_image.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/avatar/round_avatar.dart';

class Avatar extends StatelessWidget {
  final Uri? mxContent;
  final String? name;
  final double size;
  final void Function()? onTap;
  final double fontSize;
  final List<BoxShadow>? boxShadows;
  final Color? textColor;
  final bool keepAlive;

  const Avatar({
    this.mxContent,
    this.name,
    this.size = AvatarStyle.defaultSize,
    this.onTap,
    this.fontSize = AvatarStyle.defaultFontSize,
    this.boxShadows,
    this.textColor,
    this.keepAlive = false,
    super.key,
  });

  /// Sizes a Matrix server usually keeps.
  static const _thumbnailSizes = [240, 480, 600];

  /// Null: too large, show the original.
  static int? _thumbnailSize(double pixels) =>
      _thumbnailSizes.firstWhereOrNull((size) => size >= pixels);

  /// The largest thumbnail of [mxContent] that an [Avatar] already loaded.
  static Uint8List? cachedThumbnail(Uri? mxContent) => _thumbnailSizes.reversed
      .map(
        (size) => MxcImageCacheManager.instance.getImage(
          MxcImageCacheManager.thumbnailKey('$mxContent', size),
        ),
      )
      .nonNulls
      .firstOrNull;

  @override
  Widget build(BuildContext context) {
    final thumbnailSize = _thumbnailSize(
      size * MediaQuery.devicePixelRatioOf(context),
    );
    return Material(
      color: Colors.transparent,
      type: MaterialType.transparency,
      shadowColor: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(size / 2),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size / 2),
          child: MxcImage(
            // The image loads once per state: another size is another load.
            key: Key('$mxContent#$thumbnailSize'),
            uri: mxContent,
            fit: BoxFit.cover,
            width: size,
            height: size,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context) * 2)
                .round(),
            cacheKey: mxContent.toString(),
            animated: true,
            isThumbnail: false,
            stillThumbnailSize: thumbnailSize,
            placeholder: (context) => _fallbackAvatar(),
            keepAlive: keepAlive,
          ),
        ),
      ),
    );
  }

  Widget _fallbackAvatar() {
    final fallbackLetters = name?.getShortcutNameForAvatar() ?? '@';
    return RoundAvatar(
      size: size,
      text: fallbackLetters,
      boxShadows: boxShadows,
      textStyle: TextStyle(
        fontSize: fontSize,
        color: textColor ?? AvatarStyle.defaultTextColor(_havePicture),
        fontFamily: AvatarStyle.fontFamily,
        fontWeight: AvatarStyle.fontWeight,
      ),
    );
  }

  bool get _havePicture {
    return mxContent == null ||
        mxContent.toString().isEmpty ||
        mxContent.toString() == 'null';
  }
}
