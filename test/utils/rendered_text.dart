import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

extension RenderedText on WidgetTester {
  RenderParagraph paragraph(Finder text) => renderObject<RenderParagraph>(text);

  double renderedTenUnits(Finder text) => paragraph(text).textScaler.scale(10);

  bool isFullyShown(Finder text) => !paragraph(text).didExceedMaxLines;
}
