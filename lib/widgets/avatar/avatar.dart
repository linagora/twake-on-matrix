import 'package:collection/collection.dart';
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

  /// Sizes a Matrix server usually keeps. Null: too large, show the original.
  static int? _thumbnailSize(double pixels) =>
      const [240, 480, 600].firstWhereOrNull((size) => size >= pixels);

  @override
  Widget build(BuildContext context) {
    final thumbnailSize = _thumbnailSize(
      size * MediaQuery.devicePixelRatioOf(context),
    );
    final cacheKey = thumbnailSize == null
        ? mxContent.toString()
        : '$mxContent#$thumbnailSize';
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
            // The image is read under this key: another size is another load.
            key: Key(cacheKey),
            uri: mxContent,
            fit: BoxFit.cover,
            width: size,
            height: size,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context) * 2)
                .round(),
            cacheKey: cacheKey,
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
