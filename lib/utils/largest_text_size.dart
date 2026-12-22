import 'dart:math';

import 'package:flutter/material.dart';

Size largestTextSize(
  BuildContext context,
  Iterable<String> texts,
  TextStyle? style,
) {
  final bold = MediaQuery.boldTextOf(context)
      ? const TextStyle(fontWeight: FontWeight.bold)
      : null;
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  );
  final textStyle = DefaultTextStyle.of(context).style.merge(style).merge(bold);
  var largest = Size.zero;
  for (final text in texts) {
    painter
      ..text = TextSpan(text: text, style: textStyle)
      ..layout();
    largest = Size(
      max(largest.width, painter.width),
      max(largest.height, painter.height),
    );
  }
  painter.dispose();
  return largest;
}
