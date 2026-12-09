import 'package:flutter/material.dart';
import 'package:flutter_matrix_html/text_parser.dart';
import 'package:twake_chat/config/themes.dart';

class MentionedUser extends StatelessWidget {
  final String displayName;
  final String url;
  final OnPillTap? onTap;
  final TextStyle? textStyle;
  final int? maxLines;

  /// A mention of the reader or `@room`: orange instead of blue.
  final bool own;

  const MentionedUser({
    super.key,
    required this.displayName,
    required this.url,
    this.textStyle,
    this.onTap,
    this.maxLines,
    this.own = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = TwakeThemes.mentionPillColors(context, own: own);
    return InkWell(
      onTap: () {
        onTap?.call(url);
      },
      mouseCursor: SystemMouseCursors.click,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.block,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            displayName,
            style: textStyle?.copyWith(
              color: colors.name,
              fontWeight: FontWeight.w600,
            ),
            maxLines: maxLines,
            overflow: TextOverflow.clip,
          ),
        ),
      ),
    );
  }
}
