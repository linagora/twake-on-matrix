import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

extension RenderedText on WidgetTester {
  RenderParagraph paragraph(Finder text) => renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText), matchRoot: true),
  );

  List<List<Rect>> wordBoxes(Finder text) {
    final render = paragraph(text);
    final origin = render.localToGlobal(Offset.zero);
    return [
      for (final word in RegExp(r'\S+').allMatches(render.text.toPlainText()))
        [
          for (final box in render.getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          ))
            box.toRect().shift(origin),
        ],
    ];
  }

  bool keepsWordsWhole(Finder text) => wordBoxes(
    text,
  ).every((boxes) => boxes.map((box) => box.top.round()).toSet().length <= 1);

  List<Rect> textLines(Finder text) {
    final lines = <int, Rect>{};
    for (final box in wordBoxes(text).expand((boxes) => boxes)) {
      lines.update(box.top.round(), box.expandToInclude, ifAbsent: () => box);
    }
    return lines.values.toList();
  }

  double renderedTenUnits(Finder text) => paragraph(text).textScaler.scale(10);

  bool isFullyShown(Finder text) {
    final render = paragraph(text);
    final singleLine = !render.softWrap || render.maxLines == 1;
    return !render.didExceedMaxLines &&
        (!singleLine ||
            render.getMaxIntrinsicWidth(double.infinity) <=
                render.size.width + 0.5);
  }
}
