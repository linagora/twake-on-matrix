import 'package:flutter/material.dart';

typedef PollRowColors = ({Color background, Color border});

typedef PollRowSet = ({PollRowColors idle, PollRowColors chosen});

typedef PollInk = ({Color accent, Color check, Color onCheck, Color label});

class PollStyle {
  const PollStyle._({required this.rows, required this.ink});

  static const _idleBorderAlpha = 0.4;

  /// The roles of the theme, as PollCard.tsx: the option I chose is tinted with
  /// the primary colour, the others stay on paper.
  PollStyle._of(ColorScheme colors)
    : this._(
        rows: (
          idle: (
            background: colors.surfaceContainerLowest,
            border: colors.primary.withValues(alpha: _idleBorderAlpha),
          ),
          chosen: (background: colors.primaryContainer, border: colors.primary),
        ),
        ink: (
          accent: colors.onPrimaryContainer,
          check: colors.primary,
          onCheck: colors.onPrimary,
          label: colors.onSurface,
        ),
      );

  static const rowMinHeight = 44.0;
  static const rowPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 10);
  static const rowRadius = BorderRadius.all(Radius.circular(12));
  static const rowBorderWidth = 1.5;
  static const rowGap = 10.0;
  static const markerSize = 22.0;
  static const colorDuration = Duration(milliseconds: 200);
  static const colorCurve = Curves.easeOut;

  final PollRowSet rows;
  final PollInk ink;

  factory PollStyle.of(BuildContext context) =>
      PollStyle._of(Theme.of(context).colorScheme);

  PollRowColors rowColors(double chosenAmount) => (
    background: Color.lerp(
      rows.idle.background,
      rows.chosen.background,
      chosenAmount,
    )!,
    border: Color.lerp(rows.idle.border, rows.chosen.border, chosenAmount)!,
  );

  Color get endedBackground => rows.idle.background;

  Color get endedBar => rows.chosen.background;
}
