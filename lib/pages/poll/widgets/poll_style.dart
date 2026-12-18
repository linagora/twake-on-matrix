import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

typedef PollRowColors = ({Color background, Color border});

typedef PollRowSet = ({PollRowColors idle, PollRowColors chosen});

typedef PollInk = ({Color accent, Color check, Color onCheck, Color label});

class PollStyle {
  const PollStyle._({required this.rows, required this.ink});

  static final light = PollStyle._light(LinagoraSysColors.material());

  static final dark = PollStyle._dark(LinagoraSysColors.material());

  static const _idleBorderAlpha = 0.4;
  static const _chosenDarkAlpha = 0.24;

  PollStyle._light(LinagoraSysColors colors)
    : this._(
        rows: (
          idle: (
            background: colors.onPrimary,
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

  PollStyle._dark(LinagoraSysColors colors)
    : this._(
        rows: (
          idle: (background: colors.surfaceDark, border: colors.outlineDark),
          chosen: (
            background: colors.primaryDark.withValues(alpha: _chosenDarkAlpha),
            border: colors.primaryDark,
          ),
        ),
        ink: (
          accent: colors.primaryDark,
          check: colors.primaryDark,
          onCheck: colors.onPrimaryDark,
          label: colors.onSurfaceDark,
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

  static PollStyle of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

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
