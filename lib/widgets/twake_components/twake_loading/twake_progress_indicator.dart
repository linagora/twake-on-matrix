import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

enum TwakeProgressIndicatorSize {
  /// Inside a button, a list row or a text line.
  small(16),

  /// Pagination at the end of a list.
  medium(24),

  /// The body of a page that has no known layout.
  large(32);

  final double dimension;

  const TwakeProgressIndicatorSize(this.dimension);
}

/// The one loading indicator of the app.
///
/// Indeterminate, it follows the platform: the iOS activity indicator on Apple
/// platforms, the Material ring elsewhere. Determinate ([value] set), it is
/// always a ring over a track, so a transfer reads the same everywhere.
/// Prefer a `TwakeSkeleton` when the layout of the content is known.
class TwakeProgressIndicator extends StatelessWidget {
  static const double strokeWidth = 2;
  static const double trackOpacity = 0.16;

  /// From 0 to 1. Null is indeterminate.
  final double? value;
  final TwakeProgressIndicatorSize size;

  /// Paints in the colour that sits on the primary colour, for a filled
  /// surface such as a filled button.
  final bool onFilled;

  /// Overrides the primary or on-primary colour.
  final Color? color;

  final String? semanticsLabel;

  final Widget? center;

  const TwakeProgressIndicator({
    super.key,
    this.value,
    this.size = TwakeProgressIndicatorSize.medium,
    this.onFilled = false,
    this.color,
    this.semanticsLabel,
    this.center,
  }) : assert(
         value == null || (value >= 0 && value <= 1),
         'Value must be between 0 and 1',
       );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        this.color ??
        (onFilled ? theme.colorScheme.onPrimary : theme.colorScheme.primary);
    final value = this.value;
    final center = this.center;

    final Widget indicator;
    if (value == null && center == null && _isApple(theme.platform)) {
      indicator = CupertinoActivityIndicator(
        color: color,
        radius: size.dimension / 2,
      );
    } else {
      indicator = CircularProgressIndicator(
        value: value,
        color: color,
        backgroundColor: value == null
            ? null
            : color.withValues(alpha: trackOpacity),
        strokeWidth: strokeWidth,
        strokeCap: StrokeCap.round,
        padding: EdgeInsets.zero,
      );
    }

    return Semantics(
      label: semanticsLabel,
      value: value == null ? null : '${(value * 100).round()}%',
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size.dimension,
          child: center == null
              ? indicator
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    indicator,
                    Center(child: center),
                  ],
                ),
        ),
      ),
    );
  }

  static bool _isApple(TargetPlatform platform) => switch (platform) {
    TargetPlatform.iOS || TargetPlatform.macOS => true,
    _ => false,
  };
}
