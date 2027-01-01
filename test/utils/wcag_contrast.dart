import 'package:flutter/painting.dart';

/// The contrast ratio of WCAG 2.2 between a colour and what is under it.
abstract final class WcagContrast {
  /// [foreground] may be translucent, [background] is opaque.
  static double ratio(Color foreground, Color background) {
    assert(background.a == 1, '$background is not opaque');
    final a = Color.alphaBlend(foreground, background).computeLuminance();
    final b = background.computeLuminance();
    return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
  }
}
