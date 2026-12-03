import 'package:flutter/material.dart';

typedef PollRowColors = ({Color background, Color border});

typedef PollRowSet = ({PollRowColors idle, PollRowColors chosen});

typedef PollInk = ({Color accent, Color check, Color onCheck, Color label});

class PollStyle {
  const PollStyle._({required this.rows, required this.ink});

  static const light = PollStyle._(
    rows: (
      idle: (background: Color(0xFFF7FBFF), border: Color(0xFF9BC8FF)),
      chosen: (background: Color(0xFFC7E2FF), border: Color(0xFF0A84FF)),
    ),
    ink: (
      accent: Color(0xFF0157AD),
      check: Color(0xFF0A84FF),
      onCheck: Color(0xFFFFFFFF),
      label: Color(0xFF1C1B1F),
    ),
  );

  static const dark = PollStyle._(
    rows: (
      idle: (background: Color(0xFF1B2735), border: Color(0xFF3A5A80)),
      chosen: (background: Color(0xFF0B3A6B), border: Color(0xFF0A84FF)),
    ),
    ink: (
      accent: Color(0xFF9BC8FF),
      check: Color(0xFF0A84FF),
      onCheck: Color(0xFFFFFFFF),
      label: Color(0xFFE6E1E5),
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
}
