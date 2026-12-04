import 'package:flutter/painting.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';

class ChosenTextScaler extends TextScaler {
  const ChosenTextScaler({required this.system, required this.factor});

  ChosenTextScaler.forSize({required this.system, required TextSize size})
    : factor = switch (size) {
        TextSize.small => 0.9,
        TextSize.medium => 1.0,
        TextSize.large => 1.15,
      };

  final TextScaler system;

  final double factor;

  @override
  double scale(double fontSize) => system.scale(fontSize) * factor;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => system.textScaleFactor * factor;

  @override
  bool operator ==(Object other) =>
      other is ChosenTextScaler &&
      other.system == system &&
      other.factor == factor;

  @override
  int get hashCode => Object.hash(system, factor);
}
