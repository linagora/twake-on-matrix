import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the user gets of a [Text]: the paragraph after the text scaler.
extension RenderedText on WidgetTester {
  RenderParagraph paragraph(Finder text) => renderObject<RenderParagraph>(text);

  /// The rendered size of a glyph that is 10 units at scale 1.
  double renderedTenUnits(Finder text) => paragraph(text).textScaler.scale(10);

  /// False when the label is cut by an ellipsis or a line limit.
  bool isFullyShown(Finder text) => !paragraph(text).didExceedMaxLines;
}
