import 'package:twake_chat/utils/string_extension.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/twake_ui/twake_ui_colors.dart';

class HighlightText extends StatelessWidget {
  final String text;
  final String? searchWord;
  final TextStyle? style;
  final TextStyle? highlightStyle;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final TextAlign? textAlign;

  const HighlightText({
    super.key,
    required this.text,
    required this.searchWord,
    required this.style,
    this.highlightStyle,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final highlightColor = Theme.of(context).brightness == Brightness.dark
        ? TwakeUiColors.of(context).warning.main
        : Colors.amber[900];
    final actualHighlightStyle =
        highlightStyle ?? style?.copyWith(color: highlightColor);
    final spans = text.buildHighlightTextSpans(
      searchWord ?? '',
      style: style,
      highlightStyle: actualHighlightStyle,
    );
    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: overflow,
      softWrap: softWrap,
      textAlign: textAlign,
    );
  }
}
